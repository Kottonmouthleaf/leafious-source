import 'dart:async';
import 'dart:math';

import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import 'transports/euler_relay_transport.dart';
import 'transports/tiktok_transport.dart';
import 'transports/web_capture_transport.dart';

/// TikTok implementation of [PlatformConnector].
///
/// Owns reconnect/backoff and gift-streak bookkeeping; the actual socket work
/// is delegated to a [TikTokTransport] so we can swap relay ↔ direct.
class TikTokConnector implements PlatformConnector {
  TikTokConnector({TikTokTransport Function()? transportFactory}) : _override = transportFactory;

  /// Tests can inject a transport; otherwise options['transport'] decides:
  /// 'builtin' (default, no key) or 'euler' (backup relay, needs a key).
  final TikTokTransport Function()? _override;

  TikTokTransport _transportFactory() {
    if (_override != null) return _override();
    final mode = _config?.options['transport'];
    return mode == 'euler' ? EulerRelayTransport() : WebCaptureTransport();
  }
  final _events = StreamController<LiveEvent>.broadcast();
  final _status = StreamController<ConnectionStatus>.broadcast();

  ConnectionStatus _current = ConnectionStatus.disconnected;
  TikTokTransport? _transport;
  ConnectorConfig? _config;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _wantConnected = false;

  @override
  PlatformId get platform => PlatformId.tiktok;
  @override
  Stream<LiveEvent> get events => _events.stream;
  @override
  Stream<ConnectionStatus> get status => _status.stream;
  @override
  ConnectionStatus get currentStatus => _current;
  @override
  Future<void> moderate(String action, {int duration = 600, String userId = '', String userName = '', String messageId = ''}) =>
      Future.error(UnsupportedError('TikTok messages can only be moderated in the TikTok app'));

  @override
  bool get canSendChat => false;

  @override
  Future<void> sendChat(String message) =>
      Future.error(UnsupportedError('TikTok chat sending needs a logged-in session (planned).'));

  void _setStatus(ConnectionPhase phase, [String? message]) {
    _current = ConnectionStatus(phase, message: message);
    if (!_status.isClosed) _status.add(_current);
  }

  @override
  Future<void> connect(ConnectorConfig config) async {
    await disconnect();
    final user = config.channel.trim().replaceFirst(RegExp(r'^@'), '');
    if (user.isEmpty) throw ArgumentError('Enter a TikTok username');
    _config = ConnectorConfig(channel: user, secrets: config.secrets, options: config.options);
    _wantConnected = true;
    _attempt = 0;
    await _open();
  }

  Future<void> _open() async {
    final cfg = _config;
    if (cfg == null || !_wantConnected) return;
    _setStatus(_attempt == 0 ? ConnectionPhase.connecting : ConnectionPhase.reconnecting,
        _attempt == 0 ? 'Connecting to @${cfg.channel}…' : 'Reconnecting (attempt $_attempt)…');

    final transport = _transportFactory();
    _transport = transport;
    try {
      await transport.open(
        uniqueId: cfg.channel,
        secrets: cfg.secrets,
        onEvent: _onEvent,
        onClosed: (closed) => _onClosed(transport, closed),
      );
      if (!identical(_transport, transport)) return; // superseded
      _attempt = 0;
      _setStatus(ConnectionPhase.connected, 'Live with @${cfg.channel}');
    } catch (e) {
      if (!identical(_transport, transport)) return;
      final msg = e is StateError ? e.message : '$e';
      // Missing key etc. – don't loop.
      if (e is StateError || e is ArgumentError) {
        _wantConnected = false;
        _setStatus(ConnectionPhase.error, msg);
        return;
      }
      _scheduleRetry(TransportClosed(reason: 'Could not connect: $msg', retry: true));
    }
  }

  // ---- gift combos: TikTok sends a combo (e.g. 10× Rose) as many messages
  // and a final "combo ended" one. If that last one gets lost, the gift was
  // never counted. Close any combo that goes quiet for a few seconds.
  final Map<String, ({GiftEvent last, Timer timer})> _combos = {};
  final Map<String, ({int count, DateTime at})> _closedCombos = {}; // combos we finished ourselves

  void _onGift(GiftEvent g) {
    final key = '${g.sender.id}:${g.giftId}';
    if (!g.streakable) {
      _events.add(g);
      return;
    }
    if (g.streakEnded) {
      _combos.remove(key)?.timer.cancel();
      final finished = _closedCombos.remove(key);
      if (finished != null && finished.count >= g.repeatCount) return; // we already finished this one
      _events.add(g);
      return;
    }
    final done = _closedCombos[key];
    if (done != null) {
      // A late message from a combo we already closed: ignore it.
      if (g.repeatCount <= done.count && DateTime.now().difference(done.at) < const Duration(seconds: 15)) return;
      _closedCombos.remove(key);
    }
    _combos[key]?.timer.cancel();
    _combos[key] = (
      last: g,
      timer: Timer(const Duration(seconds: 6), () {
        final c = _combos.remove(key);
        if (c == null || _events.isClosed) return;
        _closedCombos[key] = (count: c.last.repeatCount, at: DateTime.now());
        if (_closedCombos.length > 500) _closedCombos.remove(_closedCombos.keys.first);
        _events.add(GiftEvent(
          platform: c.last.platform,
          sender: c.last.sender,
          giftId: c.last.giftId,
          giftName: c.last.giftName,
          coinValue: c.last.coinValue,
          repeatCount: c.last.repeatCount,
          streakable: true,
          streakEnded: true,
          giftImageUrl: c.last.giftImageUrl,
        ));
      }),
    );
    _events.add(g); // in-progress update (shown live, not counted yet)
  }

  void _onEvent(LiveEvent e) {
    if (_events.isClosed) return;
    if (e is GiftEvent) {
      _onGift(e);
      return;
    }
    _events.add(e);
    if (e is StreamEndEvent) {
      _wantConnected = false;
      _transport?.close();
      _setStatus(ConnectionPhase.disconnected, 'Stream ended');
    }
  }

  void _onClosed(TikTokTransport transport, TransportClosed closed) {
    if (!identical(_transport, transport)) return;
    if (!_wantConnected) return;
    if (!closed.retry) {
      _wantConnected = false;
      _setStatus(closed.code == 4005 ? ConnectionPhase.disconnected : ConnectionPhase.error, closed.reason);
      if (closed.code == 4005) _events.add(StreamEndEvent(platform: platform));
      return;
    }
    _scheduleRetry(closed);
  }

  void _scheduleRetry(TransportClosed closed) {
    if (!_wantConnected) return;
    _attempt++;
    if (_attempt > 8) {
      _wantConnected = false;
      _setStatus(ConnectionPhase.error, '${closed.reason}. Gave up after 8 attempts.');
      return;
    }
    // Exponential backoff with jitter: 2s, 4s, 8s … capped at 60s.
    final base = closed.retryAfter ??
        Duration(milliseconds: min(60000, 1000 * pow(2, _attempt).toInt()) + Random().nextInt(750));
    _setStatus(ConnectionPhase.reconnecting, '${closed.reason}. Retrying in ${base.inSeconds}s…');
    _retryTimer?.cancel();
    _retryTimer = Timer(base, _open);
  }

  @override
  Future<void> disconnect() async {
    for (final c in _combos.values) {
      c.timer.cancel();
    }
    _combos.clear();
    _wantConnected = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    final t = _transport;
    _transport = null;
    await t?.close();
    if (_current.phase != ConnectionPhase.disconnected) {
      _setStatus(ConnectionPhase.disconnected);
    }
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _events.close();
    await _status.close();
  }
}
