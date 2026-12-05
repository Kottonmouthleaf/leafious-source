import 'dart:async';
import 'dart:math';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import '../common/base_connector.dart';
import '../common/platform_auth.dart';

/// Twitch chat, read straight from Twitch's chat server anonymously
/// (ported from ChatLeaf). No login, no keys: chat, cheers (bits), subs,
/// gifted subs, raids and deleted messages.
class TwitchConnector extends BaseConnector {
  static const _irc = 'wss://irc-ws.chat.twitch.tv:443';
  WebSocketChannel? _ws;

  @override
  PlatformId get platform => PlatformId.twitch;

  String _chan = '';
  String _broadcasterId = '';

  static const _helix = 'https://api.twitch.tv/helix';

  Future<String> _bid() async {
    if (_broadcasterId.isNotEmpty) return _broadcasterId;
    final r = await PlatformAuth.call(PlatformId.twitch, 'GET', '$_helix/users?login=${Uri.encodeComponent(_chan)}');
    final data = (r?['data'] as List?) ?? const [];
    if (data.isEmpty) throw StateError('Twitch channel "$_chan" not found');
    return _broadcasterId = '${data.first['id']}';
  }

  @override
  bool get canSendChat => PlatformAuth.token(PlatformId.twitch) != null;

  @override
  Future<void> sendChat(String message) async {
    final me = PlatformAuth.token(PlatformId.twitch);
    if (me == null) throw StateError('Sign in to Twitch in Settings to send messages');
    final r = await PlatformAuth.call(PlatformId.twitch, 'POST', '$_helix/chat/messages',
        body: {'broadcaster_id': await _bid(), 'sender_id': me.userId, 'message': message});
    final d = (r?['data'] as List?) ?? const [];
    if (d.isNotEmpty && d.first['is_sent'] == false) {
      throw StateError('Twitch didn\'t send it: ${d.first['drop_reason']?['message'] ?? 'blocked'}');
    }
  }

  @override
  Future<void> moderate(String action, {int duration = 600, String userId = '', String userName = '', String messageId = ''}) async {
    final me = PlatformAuth.token(PlatformId.twitch);
    if (me == null) throw StateError('Sign in to Twitch in Settings to use mod buttons');
    final q = 'broadcaster_id=${await _bid()}&moderator_id=${me.userId}';
    switch (action) {
      case 'timeout':
      case 'ban':
        await PlatformAuth.call(PlatformId.twitch, 'POST', '$_helix/moderation/bans?$q', body: {
          'data': {'user_id': userId, 'reason': 'via Leafious', if (action == 'timeout') 'duration': duration},
        });
      case 'unban':
        await PlatformAuth.call(PlatformId.twitch, 'DELETE', '$_helix/moderation/bans?$q&user_id=$userId');
      case 'delete':
        await PlatformAuth.call(PlatformId.twitch, 'DELETE', '$_helix/moderation/chat?$q&message_id=$messageId');
    }
  }

  @override
  Future<void> session(String channel, int gen) async {
    final chan = channel.toLowerCase();
    if (chan != _chan) _broadcasterId = '';
    _chan = chan;
    final ws = IOWebSocketChannel.connect(Uri.parse(_irc), connectTimeout: const Duration(seconds: 15));
    _ws = ws;
    await ws.ready;
    void send(String s) => ws.sink.add('$s\r\n');
    send('CAP REQ :twitch.tv/tags twitch.tv/commands');
    send('PASS SCHMOOPIIE');
    send('NICK justinfan${10000 + Random().nextInt(80000)}');
    send('JOIN #$chan');

    await for (final data in ws.stream) {
      if (!alive(gen)) break;
      for (final line in '$data'.split('\r\n')) {
        if (line.isEmpty) continue;
        if (line.startsWith('PING')) {
          send('PONG${line.substring(4)}');
          continue;
        }
        _handle(_Irc.parse(line), chan);
      }
    }
    if (alive(gen)) throw StateError('Twitch closed the chat connection');
  }

  void _handle(_Irc m, String chan) {
    final last = m.params.isEmpty ? '' : m.params.last;
    switch (m.command) {
      case '366':
      case 'ROOMSTATE':
        setStatus(ConnectionPhase.connected, 'Reading twitch.tv/$chan');
      case 'NOTICE':
        if (last.contains('suspended') || last.contains('does not exist')) {
          setStatus(ConnectionPhase.error, last);
        }
      case 'PRIVMSG':
        final u = _user(m);
        var text = last;
        if (text.startsWith('\u0001ACTION ')) {
          text = text.substring(8).replaceAll('\u0001', '');
        }
        final bits = int.tryParse(m.tags['bits'] ?? '') ?? 0;
        if (bits > 0) {
          emit(GiftEvent(
            platform: platform,
            sender: u,
            giftId: 0,
            giftName: 'Bits',
            coinValue: 1,
            repeatCount: bits,
            streakable: false,
            streakEnded: true,
            amountText: '$bits bits',
            message: text,
          ));
        }
        emit(ChatEvent(platform: platform, sender: u, message: text, id: m.tags['id'], firstMessage: m.tags['first-msg'] == '1'));
      case 'USERNOTICE':
        final who = (m.tags['display-name'] ?? '').isNotEmpty ? m.tags['display-name']! : (m.tags['login'] ?? 'someone');
        final nu = LiveUser(id: m.tags['user-id'] ?? who, username: m.tags['login'] ?? who, displayName: who);
        final months = int.tryParse(m.tags['msg-param-cumulative-months'] ?? '') ?? 1;
        switch (m.tags['msg-id']) {
          case 'sub':
            emit(SubscribeEvent(platform: platform, sender: nu, months: 1, label: 'subscribed'));
          case 'resub':
            emit(SubscribeEvent(platform: platform, sender: nu, months: months, label: 'resubscribed · $months months'));
          case 'subgift':
            emit(_giftedSubs(nu, 1, to: m.tags['msg-param-recipient-display-name']));
          case 'submysterygift':
            emit(_giftedSubs(nu, int.tryParse(m.tags['msg-param-mass-gift-count'] ?? '') ?? 1));
          case 'raid':
            final raider = m.tags['msg-param-displayName'] ?? who;
            emit(RaidEvent(
              platform: platform,
              sender: LiveUser(id: nu.id, username: m.tags['msg-param-login'] ?? raider, displayName: raider),
              viewers: int.tryParse(m.tags['msg-param-viewerCount'] ?? '') ?? 0,
            ));
          case 'announcement':
            emit(ChatEvent(platform: platform, sender: _user(m), message: '📣 $last', id: m.tags['id']));
        }
      case 'CLEARMSG':
        final del = m.tags['target-msg-id'];
        if (del != null) emit(MessageDeletedEvent(platform: platform, messageId: del));
    }
  }

  /// A gifted sub counts like a $5 gift (500 "coins") so gift actions fire.
  GiftEvent _giftedSubs(LiveUser u, int n, {String? to}) => GiftEvent(
        platform: platform,
        sender: u,
        giftId: 1,
        giftName: n == 1 && to != null ? 'a sub to $to' : '$n gifted subs',
        coinValue: 500,
        repeatCount: n,
        streakable: false,
        streakEnded: true,
        amountText: n == 1 ? '1 gifted sub' : '$n gifted subs',
      );

  LiveUser _user(_Irc m) {
    final login = m.prefix.split('!').first;
    final display = (m.tags['display-name'] ?? '').isNotEmpty ? m.tags['display-name']! : login;
    var owner = false, mod = false, sub = false;
    for (final b in (m.tags['badges'] ?? '').split(',')) {
      switch (b.split('/').first) {
        case 'broadcaster':
          owner = true;
        case 'moderator':
          mod = true;
        case 'subscriber':
        case 'founder':
          sub = true;
      }
    }
    final color = m.tags['color'];
    return LiveUser(
      id: m.tags['user-id'] ?? login,
      username: login,
      displayName: display,
      isOwner: owner,
      isModerator: mod || owner,
      isSubscriber: sub,
      color: (color != null && color.isNotEmpty) ? color : null,
    );
  }

  @override
  Future<void> closeSession() async {
    final ws = _ws;
    _ws = null;
    try {
      await ws?.sink.close();
    } catch (_) {}
  }
}

class _Irc {
  _Irc(this.tags, this.prefix, this.command, this.params);
  final Map<String, String> tags;
  final String prefix;
  final String command;
  final List<String> params;

  static _Irc parse(String raw) {
    var line = raw;
    final tags = <String, String>{};
    if (line.startsWith('@')) {
      final sp = line.indexOf(' ');
      if (sp < 0) return _Irc(tags, '', '', const []);
      for (final kv in line.substring(1, sp).split(';')) {
        final i = kv.indexOf('=');
        if (i < 0) {
          tags[kv] = '';
        } else {
          tags[kv.substring(0, i)] = _unescape(kv.substring(i + 1));
        }
      }
      line = line.substring(sp + 1);
    }
    var prefix = '';
    if (line.startsWith(':')) {
      final sp = line.indexOf(' ');
      if (sp < 0) return _Irc(tags, '', '', const []);
      prefix = line.substring(1, sp);
      line = line.substring(sp + 1);
    }
    List<String> params;
    final i = line.indexOf(' :');
    if (i >= 0) {
      params = [...line.substring(0, i).split(' ').where((s) => s.isNotEmpty), line.substring(i + 2)];
    } else {
      params = line.split(' ').where((s) => s.isNotEmpty).toList();
    }
    final command = params.isEmpty ? '' : params.first;
    return _Irc(tags, prefix, command, params.isEmpty ? const [] : params.sublist(1));
  }

  static String _unescape(String v) => v.contains(r'\')
      ? v.replaceAll(r'\s', ' ').replaceAll(r'\:', ';').replaceAll(r'\\', r'\').replaceAll(r'\r', '').replaceAll(r'\n', '')
      : v;
}
