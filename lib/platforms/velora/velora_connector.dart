import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/app_log.dart';
import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import '../common/base_connector.dart';
import 'velora_auth.dart';

/// Velora (velora.tv) chat, read live with no login.
///
/// Velora's public chat socket (developer.velora.tv/docs/chat-websocket) is
/// Socket.IO on the `/chat` namespace. Without a token you join as a
/// read-only guest, which is all Leafious needs to read chat:
///   connect  wss://api.velora.tv/socket.io/?EIO=4&transport=websocket
///   "40/chat,{}"                                  join the namespace
///   42/chat,["joinChannel",{"channelId":"name"}]  subscribe to a channel
///   42/chat,["newMessage",{...}]                   chat arrives
/// The Socket.IO framing is done by hand so no extra package is needed.
class VeloraConnector extends BaseConnector {
  static const _api = 'https://api.velora.tv';
  static const _socket = 'wss://api.velora.tv/socket.io/?EIO=4&transport=websocket';
  static const _ns = '/chat';

  WebSocketChannel? _ws;
  Timer? _viewerTimer;
  Timer? _heartbeat;
  String _channel = '';
  final Set<String> _loggedEvents = {};
  http.Client? _sse;
  bool _eventsLive = false;

  @override
  PlatformId get platform => PlatformId.velora;

  // ------------------------------------------------------------ viewers
  @override
  void onStart(String channel, int gen) {
    _channel = channel.toLowerCase();
    _viewerTimer?.cancel();
    unawaited(_pollViewers(gen));
    _viewerTimer = Timer.periodic(const Duration(seconds: 60), (_) => _pollViewers(gen));
    _eventsLive = false;
    final me = VeloraAuth.account;
    if (VeloraAuth.signedIn && (me == null || me.username.toLowerCase() == _channel)) {
      unawaited(_eventsLoop(gen));
    }
  }

  // ------------------------------------------- alerts (signed in, Events API)
  /// Volts, subs, gifted subs, follows and raids for the signed-in channel,
  /// over Server-Sent Events (developer.velora.tv/docs/events-api).
  Future<void> _eventsLoop(int gen) async {
    var fails = 0;
    while (alive(gen) && VeloraAuth.signedIn) {
      try {
        final tok = await VeloraAuth.accessToken(force: fails > 0);
        if (tok == null) return;
        final client = http.Client();
        _sse = client;
        final req = http.Request('GET', Uri.parse('$_api/api/events/stream'))
          ..headers.addAll({'Authorization': 'Bearer $tok', 'Accept': 'text/event-stream', 'Cache-Control': 'no-cache'});
        final res = await client.send(req).timeout(const Duration(seconds: 20));
        if (res.statusCode == 401 || res.statusCode == 403) throw StateError('alerts sign-in rejected (${res.statusCode})');
        if (res.statusCode >= 400) throw StateError('alerts answered ${res.statusCode}');
        _eventsLive = true;
        fails = 0;
        AppLog.i('velora: alerts connected');
        String? name;
        final data = StringBuffer();
        await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter())) {
          if (!alive(gen)) break;
          if (line.isEmpty) {
            if (data.isNotEmpty) _onAlert(name, data.toString());
            name = null;
            data.clear();
          } else if (line.startsWith('event:')) {
            name = line.substring(6).trim();
          } else if (line.startsWith('data:')) {
            if (data.isNotEmpty) data.write('\n');
            data.write(line.substring(5).trimLeft());
          }
        }
      } catch (e) {
        fails++;
        AppLog.i('velora: alerts ended ($e)');
      } finally {
        _eventsLive = false;
        _sse?.close();
        _sse = null;
      }
      if (!alive(gen)) return;
      await Future<void>.delayed(Duration(seconds: fails > 5 ? 60 : 5 * (fails + 1)));
    }
  }

  void _onAlert(String? sseName, String raw) {
    dynamic env;
    try {
      env = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (env is! Map) return;
    final name = '${env['event'] ?? sseName ?? ''}';
    final d = env['data'] is Map ? env['data'] as Map : env;
    switch (name) {
      case 'channel.volts':
        _volts(d);
      case 'channel.subscribe':
        _sub(d);
      case 'channel.subscription.gift':
        _giftSubs(d);
      case 'channel.follow':
        emit(FollowEvent(platform: platform, sender: _user(d)));
      case 'channel.raid':
        emit(RaidEvent(platform: platform, sender: _user(d, prefix: 'from'), viewers: _findNum(d, const ['viewerCount']) ?? 0));
      case 'stream.online':
        setStatus(ConnectionPhase.connected, 'Reading velora.tv/$_channel · you\'re live');
      case 'stream.offline':
        setStatus(ConnectionPhase.connected, 'Reading velora.tv/$_channel · stream ended');
      case 'chat.message':
      case 'connected':
      case 'ping':
      case 'heartbeat':
        break; // chat already comes from the chat socket
      default:
        if (_loggedEvents.add('alert:$name')) {
          AppLog.i('velora: alert "$name" ${raw.length > 300 ? raw.substring(0, 300) : raw}');
        }
    }
  }

  // ------------------------------------------------------------ sending
  @override
  bool get canSendChat => VeloraAuth.signedIn;

  @override
  Future<void> sendChat(String message) async {
    final tok = await VeloraAuth.accessToken();
    if (tok == null) throw StateError('Sign in with Velora in Settings to send chat');
    final me = VeloraAuth.account;
    final target = (me != null && me.id.isNotEmpty && me.username.toLowerCase() == _channel) ? me.id : _channel;
    final res = await http
        .post(Uri.parse('$_api/api/integrations/oauth/chat/channels/${Uri.encodeComponent(target)}/messages'),
            headers: {'Authorization': 'Bearer $tok', 'Content-Type': 'application/json', 'Accept': 'application/json'},
            body: jsonEncode({'message': message.length > 500 ? message.substring(0, 500) : message}))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode >= 400) throw StateError('Velora did not send it (${res.statusCode})');
  }

  Future<void> _pollViewers(int gen) async {
    try {
      final res = await http.get(Uri.parse('$_api/api/streams/user/$_channel'), headers: {
        'Accept': 'application/json',
        'User-Agent': BaseConnector.browserUA,
      }).timeout(const Duration(seconds: 15));
      if (!alive(gen) || res.statusCode >= 400) return;
      final n = _findNum(jsonDecode(res.body), const ['viewerCount', 'viewer_count', 'currentViewers', 'viewers']);
      if (n != null) emit(ViewerCountEvent(platform: platform, viewers: n));
    } catch (_) {/* offline or not live */}
  }

  // ------------------------------------------------------------ session
  @override
  Future<void> session(String channel, int gen) async {
    final ws = IOWebSocketChannel.connect(
      Uri.parse(_socket),
      headers: {'Origin': 'https://velora.tv', 'User-Agent': BaseConnector.browserUA},
      connectTimeout: const Duration(seconds: 15),
    );
    _ws = ws;
    await ws.ready;
    void send(String frame) => ws.sink.add(frame);
    void emitIo(String event, [Object? data]) =>
        send('42$_ns,${jsonEncode([event, if (data != null) data])}');

    await for (final raw in ws.stream) {
      if (!alive(gen)) break;
      final f = '$raw';
      if (f.isEmpty) continue;
      switch (f[0]) {
        case '0': // Engine.IO open -> join the /chat namespace as a guest
          send('40$_ns,{}');
        case '2': // ping
          send('3');
        case '1': // close
          throw StateError('Velora closed the chat connection');
        case '4':
          if (f.length < 2) continue;
          final body = f.substring(2);
          if (!body.startsWith(_ns)) continue; // not our namespace
          final payload = body.substring(_ns.length).replaceFirst(RegExp(r'^,'), '');
          switch (f[1]) {
            case '0': // namespace connected
              emitIo('joinChannel', {'channelId': _channel});
              setStatus(ConnectionPhase.connected, 'Reading velora.tv/$_channel');
              _heartbeat?.cancel();
              _heartbeat = Timer.periodic(const Duration(seconds: 90), (_) {
                try {
                  emitIo('heartbeat');
                } catch (_) {}
              });
            case '4': // connect error
              throw StateError('Velora refused the chat connection $payload');
            case '1':
              throw StateError('Velora ended the chat session');
            case '2': // event, maybe with an ack id before the array
              final at = payload.indexOf('[');
              if (at < 0) continue;
              try {
                final list = jsonDecode(payload.substring(at));
                if (list is List && list.isNotEmpty) {
                  _handle('${list[0]}', list.length > 1 ? list[1] : null);
                }
              } catch (_) {}
          }
      }
    }
    if (alive(gen)) throw StateError('Velora closed the chat connection');
  }

  // ------------------------------------------------------------- events
  void _handle(String event, dynamic d) {
    switch (event) {
      case 'newMessage':
      case 'chatMessage':
      case 'chat.message':
        _message(d);
        return;
      case 'viewer_count_update':
      case 'viewerCountUpdate':
        final n = d is num ? d.toInt() : _findNum(d, const ['viewerCount', 'viewer_count', 'count', 'viewers']);
        if (n != null) emit(ViewerCountEvent(platform: platform, viewers: n));
        return;
      case 'userJoined':
      case 'userLeft':
      case 'commandResult':
      case 'moderationNotice':
      case 'messagePinned':
      case 'bannedViewerJoined':
      case 'bannedViewerLeft':
      case 'userTimedOut':
      case 'chatCleared':
      case 'userBanned':
      case 'pong':
      case 'heartbeat':
        return;
    }
    // Support events aren't documented for the guest socket yet, so match by
    // name and log each new event once - the log shows what Velora sends.
    if (_loggedEvents.add(event)) {
      final sample = jsonEncode(d);
      AppLog.i('velora: event "$event" ${sample.length > 300 ? sample.substring(0, 300) : sample}');
    }
    final e = event.toLowerCase();
    if (d is! Map || _eventsLive) return;
    if (e.contains('volt') || e.contains('tip') || e.contains('donat')) {
      _volts(d);
    } else if (e.contains('gift')) {
      _giftSubs(d);
    } else if (e.contains('subscri') || e == 'sub' || e.contains('resub')) {
      _sub(d);
    } else if (e.contains('follow')) {
      emit(FollowEvent(platform: platform, sender: _user(d)));
    } else if (e.contains('raid')) {
      emit(RaidEvent(
        platform: platform,
        sender: _user(d, prefix: 'from'),
        viewers: _findNum(d, const ['viewerCount', 'viewers', 'count']) ?? 0,
      ));
    }
  }

  void _message(dynamic raw) {
    if (raw is! Map) return;
    final d = raw['message'] is Map ? raw['message'] as Map : raw;
    final type = '${d['type'] ?? d['messageType'] ?? ''}'.toLowerCase();
    final special = type.contains('volt') || type.contains('gift') || (type.contains('sub') && !type.contains('chat'));
    if (special && _eventsLive) return; // the signed-in alerts feed has it
    if (type.contains('volt')) return _volts(d);
    if (type.contains('gift')) return _giftSubs(d);
    if (type.contains('sub') && !type.contains('chat')) return _sub(d);

    final text = '${d['content'] ?? d['message'] ?? d['text'] ?? ''}';
    if (text.isEmpty) return;
    final role = '${d['channelRole'] ?? d['role'] ?? ''}'.toLowerCase();
    final badges = jsonEncode(d['badges'] ?? const []).toLowerCase();
    final owner = role.contains('broadcaster') || role.contains('owner') || role.contains('streamer');
    final mod = owner || role.contains('mod') || d['isModerator'] == true || d['isMod'] == true;
    final sub = role.contains('sub') || badges.contains('sub') || d['isSubscriber'] == true || d['isSub'] == true;
    final u = _user(d, prefix: 'sender');
    emit(ChatEvent(
      platform: platform,
      id: '${d['id'] ?? d['msgId'] ?? ''}',
      sender: LiveUser(
        id: u.id,
        username: u.username,
        displayName: u.displayName,
        avatarUrl: u.avatarUrl,
        isOwner: owner,
        isModerator: mod,
        isSubscriber: sub,
        color: u.color,
      ),
      message: text,
    ));
  }

  void _volts(Map d) {
    final amount = _findNum(d, const ['amount', 'volts', 'quantity']) ?? 0;
    emit(GiftEvent(
      platform: platform,
      sender: _user(d),
      giftId: DateTime.now().millisecondsSinceEpoch,
      giftName: 'Volts',
      coinValue: 1,
      repeatCount: amount <= 0 ? 1 : amount,
      streakable: false,
      streakEnded: true,
      amountText: '$amount Volts',
      message: d['message'] is String ? d['message'] as String : null,
    ));
  }

  void _giftSubs(Map d) {
    final n = _findNum(d, const ['quantity', 'count', 'amount']) ?? 1;
    emit(GiftEvent(
      platform: platform,
      sender: _user(d, prefix: 'gifter'),
      giftId: DateTime.now().millisecondsSinceEpoch,
      giftName: n == 1 ? 'a gifted sub' : '$n gifted subs',
      coinValue: 500,
      repeatCount: n,
      streakable: false,
      streakEnded: true,
      amountText: n == 1 ? '1 gifted sub' : '$n gifted subs',
    ));
  }

  void _sub(Map d) {
    final months = _findNum(d, const ['months', 'cumulativeMonths']) ?? 1;
    emit(SubscribeEvent(
      platform: platform,
      sender: _user(d),
      months: months,
      label: months > 1 ? 'resubscribed · $months months' : 'subscribed',
    ));
  }

  // ------------------------------------------------------------ helpers
  /// Reads a user from `sender: {...}`, `user: {...}` or flat fields like
  /// `username` / `fromUsername` / `gifterDisplayName`.
  static LiveUser _user(Map d, {String prefix = ''}) {
    Map src = d;
    for (final k in [if (prefix.isNotEmpty) prefix, 'sender', 'user', 'author']) {
      if (d[k] is Map) {
        src = d[k] as Map;
        break;
      }
    }
    String? pick(List<String> keys) {
      for (final k in keys) {
        for (final key in [if (prefix.isNotEmpty && src == d) '$prefix${k[0].toUpperCase()}${k.substring(1)}', k]) {
          final v = src[key];
          if (v != null && '$v'.isNotEmpty) return '$v';
        }
      }
      return null;
    }

    final senderString = d['sender'] is String ? d['sender'] as String : null;
    final username = pick(['username', 'user', 'name', 'login']) ?? senderString ?? 'someone';
    final display = pick(['displayName', 'display_name']) ?? username;
    return LiveUser(
      id: pick(['userId', 'id']) ?? username.toLowerCase(),
      username: username,
      displayName: display,
      avatarUrl: pick(['avatarUrl', 'avatar', 'profilePicture', 'profileImage', 'profile_image']),
      color: pick(['color', 'accentColor', 'nameColor']),
    );
  }

  /// First number found under any of [keys], searching nested maps.
  static int? _findNum(dynamic v, List<String> keys, [int depth = 0]) {
    if (depth > 4) return null;
    if (v is Map) {
      for (final k in keys) {
        final x = v[k];
        if (x is num) return x.toInt();
        if (x is String && int.tryParse(x) != null) return int.parse(x);
      }
      for (final x in v.values) {
        final r = _findNum(x, keys, depth + 1);
        if (r != null) return r;
      }
    } else if (v is List) {
      for (final x in v.take(5)) {
        final r = _findNum(x, keys, depth + 1);
        if (r != null) return r;
      }
    }
    return null;
  }

  @override
  Future<void> closeSession() async {
    _viewerTimer?.cancel();
    _heartbeat?.cancel();
    _sse?.close();
    _sse = null;
    final ws = _ws;
    _ws = null;
    try {
      await ws?.sink.close();
    } catch (_) {}
  }
}
