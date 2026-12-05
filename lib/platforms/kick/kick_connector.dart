import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import '../../core/app_log.dart';
import '../common/base_connector.dart';
import '../common/platform_auth.dart';
import '../common/web_fetch.dart';

/// Kick chat, subs, gifted subs, Kicks, hosts and follows - read live from
/// Kick's own chat socket, no login needed (ported from ChatLeaf).
class KickConnector extends BaseConnector {
  static const _socket =
      'wss://ws-us2.pusher.com/app/32cbd69e4b950bf97679?protocol=7&client=js&version=8.4.0&flash=false';
  WebSocketChannel? _ws;
  Timer? _viewerTimer;
  int _chatroomId = 0;
  int _channelId = 0;
  int _userId = 0;

  static const _kickApi = 'https://api.kick.com/public/v1';

  @override
  bool get canSendChat => PlatformAuth.token(PlatformId.kick) != null;

  @override
  Future<void> sendChat(String message) async {
    if (PlatformAuth.token(PlatformId.kick) == null) throw StateError('Sign in to Kick in Settings to send messages');
    if (_userId == 0) throw StateError('Still connecting to Kick');
    await PlatformAuth.call(PlatformId.kick, 'POST', '$_kickApi/chat',
        body: {'broadcaster_user_id': _userId, 'content': message, 'type': 'user'});
  }

  @override
  Future<void> moderate(String action, {int duration = 600, String userId = '', String userName = '', String messageId = ''}) async {
    if (PlatformAuth.token(PlatformId.kick) == null) throw StateError('Sign in to Kick in Settings to use mod buttons');
    final uid = int.tryParse(userId) ?? 0;
    switch (action) {
      case 'timeout':
      case 'ban':
        await PlatformAuth.call(PlatformId.kick, 'POST', '$_kickApi/moderation/bans', body: {
          'broadcaster_user_id': _userId,
          'user_id': uid,
          'reason': 'via Leafious',
          if (action == 'timeout') 'duration': (duration ~/ 60).clamp(1, 10080),
        });
      case 'unban':
        await PlatformAuth.call(PlatformId.kick, 'DELETE', '$_kickApi/moderation/bans',
            body: {'broadcaster_user_id': _userId, 'user_id': uid});
      case 'delete':
        await PlatformAuth.call(PlatformId.kick, 'DELETE', '$_kickApi/chat/$messageId');
    }
  }
  String _slug = '';

  @override
  PlatformId get platform => PlatformId.kick;

  /// Kick's bot protection often refuses app requests (HTTP 403); then the
  /// channel info is read through a hidden browser instead.
  bool _useBrowser = false;
  DateTime _lastBrowserLookup = DateTime(2000);

  Future<Map<String, dynamic>> _lookup(String slug) async {
    final url = 'https://kick.com/api/v2/channels/$slug';
    if (!_useBrowser) {
      final res = await http.get(Uri.parse(url), headers: {
        'Accept': 'application/json',
        'Accept-Language': 'en-US,en;q=0.9',
        'Referer': 'https://kick.com/$slug',
        'User-Agent': BaseConnector.browserUA,
      }).timeout(const Duration(seconds: 15));
      if (res.statusCode == 404) throw StateError('Kick channel "$slug" not found');
      if (res.statusCode < 400) return jsonDecode(res.body) as Map<String, dynamic>;
      AppLog.i('kick: app request answered ${res.statusCode}, using the built-in browser');
      _useBrowser = true;
    }
    _lastBrowserLookup = DateTime.now();
    final text = await WebFetch.text(url);
    if (text == null) throw StateError('Kick is blocking the connection right now - try again in a minute');
    final j = jsonDecode(text);
    if (j is! Map<String, dynamic>) throw StateError('Kick channel "$slug" not found');
    if (j['chatroom'] == null && j['message'] != null) throw StateError('Kick channel "$slug" not found');
    return j;
  }

  void _viewers(Map<String, dynamic> c) {
    final live = c['livestream'];
    final n = live is Map ? (live['viewer_count'] as num?)?.toInt() ?? 0 : 0;
    emit(ViewerCountEvent(platform: platform, viewers: n));
  }

  @override
  void onStart(String channel, int gen) {
    _slug = channel.toLowerCase();
    _chatroomId = 0;
    _viewerTimer?.cancel();
    _viewerTimer = Timer.periodic(const Duration(seconds: 45), (_) async {
      if (!alive(gen)) return;
      // through the browser, check viewers less often
      if (_useBrowser && DateTime.now().difference(_lastBrowserLookup).inSeconds < 120) return;
      try {
        _viewers(await _lookup(_slug));
      } catch (_) {}
    });
  }

  @override
  Future<void> session(String channel, int gen) async {
    if (_chatroomId == 0) {
      final c = await _lookup(_slug);
      _chatroomId = ((c['chatroom'] as Map?)?['id'] as num?)?.toInt() ?? 0;
      _channelId = (c['id'] as num?)?.toInt() ?? 0;
      _userId = (c['user_id'] as num?)?.toInt() ?? 0;
      if (_chatroomId == 0) throw StateError('Kick channel has no chatroom');
      _viewers(c);
    }
    final ws = IOWebSocketChannel.connect(
      Uri.parse(_socket),
      headers: {'Origin': 'https://kick.com', 'User-Agent': BaseConnector.browserUA},
      connectTimeout: const Duration(seconds: 15),
    );
    _ws = ws;
    await ws.ready;
    void write(Object v) => ws.sink.add(jsonEncode(v));

    await for (final raw in ws.stream) {
      if (!alive(gen)) break;
      Map<String, dynamic> p;
      try {
        p = jsonDecode('$raw') as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      final event = '${p['event'] ?? ''}';
      switch (event) {
        case 'pusher:connection_established':
          for (final ch in [
            'chatrooms.$_chatroomId.v2',
            'chatroom_$_chatroomId',
            'channel.$_channelId',
            'channel_$_channelId',
          ]) {
            write({
              'event': 'pusher:subscribe',
              'data': {'auth': '', 'channel': ch},
            });
          }
        case 'pusher_internal:subscription_succeeded':
          if ('${p['channel']}'.startsWith('chatrooms.')) {
            setStatus(ConnectionPhase.connected, 'Reading kick.com/$_slug');
          }
        case 'pusher:ping':
          write({'event': 'pusher:pong', 'data': <String, dynamic>{}});
        case 'pusher:error':
          throw StateError('Kick chat error: ${p['data']}');
        default:
          final data = p['data'];
          if (data is String) {
            try {
              _handle(event, jsonDecode(data));
            } catch (_) {}
          }
      }
    }
    if (alive(gen)) throw StateError('Kick closed the chat connection');
  }

  static final _emote = RegExp(r'\[emote:\d+:([^\]]+)\]');

  void _handle(String event, dynamic d) {
    if (d is! Map) return;
    final ev = event.substring(event.lastIndexOf(r'\') + 1);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    switch (ev) {
      case 'ChatMessageEvent':
        final s = d['sender'] as Map? ?? const {};
        final identity = s['identity'] as Map? ?? const {};
        var owner = false, mod = false, sub = false;
        for (final b in (identity['badges'] as List? ?? const [])) {
          switch ((b as Map)['type']) {
            case 'broadcaster':
              owner = true;
            case 'moderator':
              mod = true;
            case 'subscriber':
            case 'founder':
              sub = true;
          }
        }
        final chatter = '${s['username'] ?? 'someone'}';
        emit(ChatEvent(
          platform: platform,
          id: '${d['id'] ?? ''}',
          sender: LiveUser(
            id: '${s['id'] ?? chatter}',
            username: '${s['slug'] ?? chatter}',
            displayName: chatter,
            isOwner: owner,
            isModerator: mod || owner,
            isSubscriber: sub,
            color: identity['color'] as String?,
          ),
          message: '${d['content'] ?? ''}'.replaceAllMapped(_emote, (m) => m[1]!),
        ));
      case 'MessageDeletedEvent':
        final delId = (d['message'] as Map?)?['id'];
        if (delId != null) emit(MessageDeletedEvent(platform: platform, messageId: '$delId'));
      case 'SubscriptionEvent':
        final subName = '${d['username'] ?? 'someone'}';
        final months = (d['months'] as num?)?.toInt() ?? 1;
        emit(SubscribeEvent(
          platform: platform,
          sender: _named(subName),
          months: months,
          label: months > 1 ? 'resubscribed · $months months' : 'subscribed',
        ));
      case 'GiftedSubscriptionsEvent':
        final gifted = (d['gifted_usernames'] as List? ?? const []).map((e) => '$e').toList();
        final n = gifted.isEmpty ? 1 : gifted.length;
        emit(GiftEvent(
          platform: platform,
          sender: _named('${d['gifter_username'] ?? 'someone'}'),
          giftId: stamp,
          giftName: n == 1 && gifted.isNotEmpty ? 'a sub to ${gifted.first}' : '$n gifted subs',
          coinValue: 500,
          repeatCount: n,
          streakable: false,
          streakEnded: true,
          amountText: n == 1 ? '1 gifted sub' : '$n gifted subs',
        ));
      case 'StreamHostEvent':
        emit(RaidEvent(
          platform: platform,
          sender: _named('${d['host_username'] ?? 'someone'}'),
          viewers: (d['number_viewers'] as num?)?.toInt() ?? 0,
        ));
      case 'KicksGifted':
        final gift = d['gift'] as Map? ?? const {};
        final amount = (gift['amount'] as num?)?.toInt() ?? 0;
        emit(GiftEvent(
          platform: platform,
          sender: _named('${(d['sender'] as Map?)?['username'] ?? 'someone'}'),
          giftId: stamp,
          giftName: '${gift['name'] ?? 'Kicks'}',
          coinValue: 1,
          repeatCount: amount <= 0 ? 1 : amount,
          streakable: false,
          streakEnded: true,
          amountText: '$amount Kicks',
          message: d['message'] as String?,
        ));
      case 'FollowersUpdated':
        final follower = d['username'];
        if (d['followed'] == true && follower is String && follower.isNotEmpty) {
          emit(FollowEvent(platform: platform, sender: _named(follower)));
        }
      case 'StreamerIsLive':
        setStatus(ConnectionPhase.connected, 'Reading kick.com/$_slug · you\'re live');
    }
  }

  static LiveUser _named(String name) => LiveUser(id: name.toLowerCase(), username: name, displayName: name);

  @override
  Future<void> closeSession() async {
    _viewerTimer?.cancel();
    final ws = _ws;
    _ws = null;
    try {
      await ws?.sink.close();
    } catch (_) {}
  }
}
