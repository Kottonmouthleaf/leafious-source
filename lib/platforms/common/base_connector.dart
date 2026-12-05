import 'dart:async';
import 'dart:math';

import '../../core/app_log.dart';
import '../../core/live_event.dart';
import '../../core/platform_connector.dart';

/// Shared plumbing for the ChatLeaf-style connectors (Twitch, Kick, YouTube):
/// status + event streams, and a "keep reconnecting until told to stop" loop.
abstract class BaseConnector implements PlatformConnector {
  final _events = StreamController<LiveEvent>.broadcast();
  final _status = StreamController<ConnectionStatus>.broadcast();
  ConnectionStatus _current = ConnectionStatus.disconnected;
  int _generation = 0;

  @override
  Stream<LiveEvent> get events => _events.stream;
  @override
  Stream<ConnectionStatus> get status => _status.stream;
  @override
  ConnectionStatus get currentStatus => _current;
  @override
  bool get canSendChat => false;

  @override
  Future<void> sendChat(String message) =>
      Future.error(UnsupportedError('Sending to ${platform.label} chat is coming soon.'));

  @override
  Future<void> moderate(String action, {int duration = 600, String userId = '', String userName = '', String messageId = ''}) =>
      Future.error(UnsupportedError('Sign in to ${platform.label} in Settings to use mod buttons'));

  /// True while this connection attempt is still the wanted one.
  bool alive(int gen) => gen == _generation;

  void emit(LiveEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  void setStatus(ConnectionPhase phase, [String? message]) {
    _current = ConnectionStatus(phase, message: message);
    if (!_status.isClosed) _status.add(_current);
  }

  /// Clean the user's input: "@name", "https://kick.com/name", " Name " → "name".
  String cleanChannel(String raw) {
    var c = raw.trim();
    c = c.replaceFirst(RegExp(r'^https?://(www\.)?[^/]+/'), '');
    c = c.replaceFirst(RegExp(r'^@'), '');
    return c.split(RegExp(r'[/?#]')).first.trim();
  }

  /// One connection session. Return normally (or throw) when it ends; the
  /// loop reconnects with backoff while the connector is still wanted.
  Future<void> session(String channel, int gen);

  /// Optional: called once per connect, e.g. to start a viewer-count poller.
  void onStart(String channel, int gen) {}

  @override
  Future<void> connect(ConnectorConfig config) async {
    await disconnect();
    final channel = cleanChannel(config.channel);
    if (channel.isEmpty) throw ArgumentError('Enter your ${platform.label} channel');
    final gen = ++_generation;
    setStatus(ConnectionPhase.connecting, 'Connecting to ${platform.label}…');
    onStart(channel, gen);
    unawaited(_loop(channel, gen));
  }

  Future<void> _loop(String channel, int gen) async {
    var fails = 0;
    while (alive(gen)) {
      try {
        await session(channel, gen);
        fails = 0;
      } catch (e) {
        fails++;
        AppLog.i('${platform.name}: session ended ($e)');
        if (!alive(gen)) return;
        setStatus(ConnectionPhase.reconnecting, 'Lost ${platform.label} chat, reconnecting… (${_short(e)})');
      }
      if (!alive(gen)) return;
      final wait = Duration(milliseconds: min(60000, 1500 * pow(2, min(fails, 6)).toInt()) + Random().nextInt(800));
      await Future<void>.delayed(wait);
    }
  }

  static String _short(Object e) {
    final s = '$e'.replaceFirst(RegExp(r'^(Exception|Bad state|HttpException|SocketException|WebSocketException): '), '');
    return s.length > 90 ? '${s.substring(0, 90)}…' : s;
  }

  @override
  Future<void> disconnect() async {
    _generation++;
    await closeSession();
    if (_current.phase != ConnectionPhase.disconnected) setStatus(ConnectionPhase.disconnected);
  }

  /// Close any open socket so the session future completes.
  Future<void> closeSession();

  @override
  Future<void> dispose() async {
    await disconnect();
    await _events.close();
    await _status.close();
  }

  static const browserUA =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36';
}
