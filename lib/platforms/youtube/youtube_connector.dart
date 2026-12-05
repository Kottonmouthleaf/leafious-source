import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import '../common/base_connector.dart';
import '../common/platform_auth.dart';

/// YouTube live chat, read from the same feed the youtube.com chat box uses,
/// so no login or API quota is needed (ported from ChatLeaf). Finds your live
/// stream from your @handle and keeps checking until you go live.
/// Chat, Super Chats, Super Stickers, memberships, gifted memberships, viewers.
class YouTubeConnector extends BaseConnector {
  static const _base = 'https://www.youtube.com';
  final http.Client _http = http.Client();
  Timer? _viewerTimer;
  String _apiKey = '';
  String _videoId = '';
  String _liveChatId = '';
  final Map<String, String> _bans = {};

  static const _yt = 'https://www.googleapis.com/youtube/v3';

  Future<String> _chatId() async {
    if (_liveChatId.isNotEmpty) return _liveChatId;
    if (_videoId.isEmpty) throw StateError('You\'re not live on YouTube right now');
    final r = await PlatformAuth.call(PlatformId.youtube, 'GET', '$_yt/videos?part=liveStreamingDetails&id=$_videoId');
    final items = (r?['items'] as List?) ?? const [];
    final id = items.isEmpty ? '' : '${items.first['liveStreamingDetails']?['activeLiveChatId'] ?? ''}';
    if (id.isEmpty) throw StateError('This YouTube stream has no active chat');
    return _liveChatId = id;
  }

  @override
  bool get canSendChat => PlatformAuth.token(PlatformId.youtube) != null;

  @override
  Future<void> sendChat(String message) async {
    if (PlatformAuth.token(PlatformId.youtube) == null) throw StateError('Sign in with Google in Settings to send on YouTube');
    await PlatformAuth.call(PlatformId.youtube, 'POST', '$_yt/liveChat/messages?part=snippet', body: {
      'snippet': {
        'liveChatId': await _chatId(),
        'type': 'textMessageEvent',
        'textMessageDetails': {'messageText': message},
      },
    });
  }

  @override
  Future<void> moderate(String action, {int duration = 600, String userId = '', String userName = '', String messageId = ''}) async {
    if (PlatformAuth.token(PlatformId.youtube) == null) throw StateError('Sign in with Google in Settings to use mod buttons');
    switch (action) {
      case 'timeout':
      case 'ban':
        final r = await PlatformAuth.call(PlatformId.youtube, 'POST', '$_yt/liveChat/bans?part=snippet', body: {
          'snippet': {
            'liveChatId': await _chatId(),
            'type': action == 'timeout' ? 'temporary' : 'permanent',
            if (action == 'timeout') 'banDurationSeconds': duration,
            'bannedUserDetails': {'channelId': userId},
          },
        });
        if (r?['id'] != null) _bans[userId] = '${r['id']}';
      case 'unban':
        final ban = _bans[userId];
        if (ban == null) throw StateError('Unban works for bans made in Leafious this session - use YouTube Studio for older ones');
        await PlatformAuth.call(PlatformId.youtube, 'DELETE', '$_yt/liveChat/bans?id=$ban');
      case 'delete':
        await PlatformAuth.call(PlatformId.youtube, 'DELETE', '$_yt/liveChat/messages?id=$messageId');
    }
  }
  String _clientVer = '';

  @override
  PlatformId get platform => PlatformId.youtube;

  static final _reCanonical = RegExp(r'<link rel="canonical" href="https://www\.youtube\.com/watch\?v=([\w-]{11})"');
  static final _reApiKey = RegExp(r'"INNERTUBE_API_KEY":"([^"]+)"');
  static final _reClientVer = RegExp(r'"INNERTUBE_CLIENT_VERSION":"([^"]+)"');
  static final _reClientVer2 = RegExp(r'"clientVersion":"([^"]+)"');
  static final _reCont = RegExp(r'"continuation":"([^"]+)"');

  /// Accepts "@handle", "handle", a channel URL or a watch/live link.
  @override
  String cleanChannel(String raw) {
    var c = raw.trim();
    final vid = RegExp(r'(?:v=|youtu\.be/|/live/)([\w-]{11})').firstMatch(c);
    if (vid != null) return 'video:${vid[1]}';
    c = c.replaceFirst(RegExp(r'^https?://(www\.|m\.)?youtube\.com/'), '');
    c = c.split(RegExp(r'[/?#]')).first.trim();
    if (c.isEmpty) return '';
    return c.startsWith('@') || c.startsWith('channel') ? c : '@$c';
  }

  Future<String> _get(String url) async {
    final res = await _http.get(Uri.parse(url), headers: {
      'User-Agent': BaseConnector.browserUA,
      'Accept-Language': 'en-US,en;q=0.9',
      'Cookie': 'SOCS=CAI; CONSENT=YES+1', // skip the EU cookie wall
    }).timeout(const Duration(seconds: 20));
    if (res.statusCode >= 400) throw StateError('YouTube answered ${res.statusCode}');
    return res.body;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final res = await _http
        .post(Uri.parse('$_base/youtubei/v1/$path?prettyPrint=false&key=${Uri.encodeQueryComponent(_apiKey)}'),
            headers: {'Content-Type': 'application/json', 'Cookie': 'SOCS=CAI; CONSENT=YES+1'}, body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode >= 400) throw StateError('YouTube answered ${res.statusCode}');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Map<String, dynamic> get _ctx => {
        'client': {'clientName': 'WEB', 'clientVersion': _clientVer, 'hl': 'en'},
      };

  /// Video id of the current live stream, or null when not live.
  Future<String?> _findLive(String channel) async {
    if (channel.startsWith('video:')) return channel.substring(6);
    final page = await _get('$_base/$channel/live');
    final m = _reCanonical.firstMatch(page);
    if (m == null) return null;
    if (!page.contains('"isLiveNow":true') && !page.contains('"isLive":true') && !page.contains('"isUpcoming":true')) {
      return null;
    }
    return m[1];
  }

  @override
  Future<void> session(String channel, int gen) async {
    // Wait for the stream to start.
    String? vid;
    while (alive(gen)) {
      vid = await _findLive(channel);
      if (vid != null) break;
      setStatus(ConnectionPhase.connecting, 'Not live on YouTube yet - checking every 30 seconds');
      await Future<void>.delayed(const Duration(seconds: 30));
    }
    if (!alive(gen) || vid == null) return;
    if (vid != _videoId) _liveChatId = '';
    _videoId = vid;

    final page = await _get('$_base/live_chat?is_popout=1&v=$vid');
    final key = _reApiKey.firstMatch(page);
    final ver = _reClientVer.firstMatch(page) ?? _reClientVer2.firstMatch(page);
    final cont = _reCont.firstMatch(page);
    if (key == null || ver == null || cont == null) {
      setStatus(ConnectionPhase.error, 'Live chat is turned off for this YouTube stream');
      await Future<void>.delayed(const Duration(seconds: 60));
      return;
    }
    _apiKey = key[1]!;
    _clientVer = ver[1]!;
    setStatus(ConnectionPhase.connected, 'Reading youtube.com/watch?v=$vid');
    _startViewers(vid, gen);

    var c = cont[1]!;
    var fails = 0;
    while (alive(gen)) {
      Map<String, dynamic> r;
      try {
        r = await _post('live_chat/get_live_chat', {'context': _ctx, 'continuation': c});
        fails = 0;
      } catch (e) {
        if (++fails > 5) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 * fails));
        continue;
      }
      final lc = (r['continuationContents'] as Map?)?['liveChatContinuation'] as Map?;
      if (lc == null) break; // chat ended
      for (final a in (lc['actions'] as List? ?? const [])) {
        if (a is Map) _action(a);
      }
      String? next;
      var wait = 2000;
      for (final k in (lc['continuations'] as List? ?? const [])) {
        if (k is! Map) continue;
        for (final key in ['invalidationContinuationData', 'timedContinuationData', 'reloadContinuationData']) {
          final d = k[key];
          if (d is Map && (d['continuation'] as String? ?? '').isNotEmpty) {
            next = d['continuation'] as String;
            final t = (d['timeoutMs'] as num?)?.toInt() ?? 0;
            if (t > 0) wait = t;
          }
        }
      }
      if (next == null) break;
      c = next;
      await Future<void>.delayed(Duration(milliseconds: min(6000, max(1000, wait))));
    }
    if (alive(gen)) {
      setStatus(ConnectionPhase.connecting, 'YouTube stream ended - watching for the next one');
      await Future<void>.delayed(const Duration(seconds: 15));
    }
  }

  void _startViewers(String vid, int gen) {
    _viewerTimer?.cancel();
    Future<void> poll() async {
      if (!alive(gen)) return;
      try {
        final r = await _post('updated_metadata', {'context': _ctx, 'videoId': vid});
        final n = _findViewCount(r);
        if (n != null) emit(ViewerCountEvent(platform: platform, viewers: n));
      } catch (_) {}
    }

    poll();
    _viewerTimer = Timer.periodic(const Duration(seconds: 30), (_) => poll());
  }

  static int? _findViewCount(dynamic v) {
    if (v is Map) {
      final s = v['originalViewCount'];
      if (s is String) return int.tryParse(s);
      for (final x in v.values) {
        final n = _findViewCount(x);
        if (n != null) return n;
      }
    } else if (v is List) {
      for (final x in v) {
        final n = _findViewCount(x);
        if (n != null) return n;
      }
    }
    return null;
  }

  static String _text(dynamic t) {
    if (t is! Map) return '';
    final simple = t['simpleText'];
    if (simple is String) return simple;
    final b = StringBuffer();
    for (final r in (t['runs'] as List? ?? const [])) {
      if (r is! Map) continue;
      final text = r['text'];
      final emoji = r['emoji'];
      if (text is String) {
        b.write(text);
      } else if (emoji is Map) {
        final id = '${emoji['emojiId'] ?? ''}';
        final custom = emoji['isCustomEmoji'] == true;
        final shortcuts = emoji['shortcuts'] as List?;
        if (!custom && id.isNotEmpty && !id.contains('/')) {
          b.write(id);
        } else if (shortcuts != null && shortcuts.isNotEmpty) {
          b.write(shortcuts.first);
        }
      }
    }
    return b.toString();
  }

  static LiveUser _user(Map r) {
    final name = _text(r['authorName']).replaceFirst('@', '');
    final thumbs = (r['authorPhoto'] as Map?)?['thumbnails'] as List?;
    var owner = false, mod = false, member = false;
    for (final b in (r['authorBadges'] as List? ?? const [])) {
      final br = (b as Map)['liveChatAuthorBadgeRenderer'] as Map? ?? const {};
      switch ((br['icon'] as Map?)?['iconType']) {
        case 'OWNER':
          owner = true;
        case 'MODERATOR':
          mod = true;
      }
      final tip = '${br['tooltip'] ?? ''}';
      if (tip.startsWith('Member') || tip.startsWith('New member')) member = true;
    }
    return LiveUser(
      id: '${r['authorExternalChannelId'] ?? name}',
      username: name,
      displayName: name,
      avatarUrl: thumbs != null && thumbs.isNotEmpty ? '${(thumbs.last as Map)['url']}' : null,
      isOwner: owner,
      isModerator: mod || owner,
      isSubscriber: member,
    );
  }

  /// "$5.00", "€10,00", "₹199.00" → cents-ish value so gift actions can compare.
  static int _money(String s) {
    final n = double.tryParse(s.replaceAll(RegExp(r'[^0-9.,]'), '').replaceAll(',', '.')) ?? 0;
    return (n * 100).round();
  }

  void _action(Map a) {
    final del = a['markChatItemAsDeletedAction'];
    if (del is Map) {
      emit(MessageDeletedEvent(platform: platform, messageId: '${del['targetItemId']}'));
      return;
    }
    final item = (a['addChatItemAction'] as Map?)?['item'] as Map?;
    if (item == null) return;
    final text = item['liveChatTextMessageRenderer'];
    final paid = item['liveChatPaidMessageRenderer'];
    final sticker = item['liveChatPaidStickerRenderer'];
    final membership = item['liveChatMembershipItemRenderer'];
    final giftBuy = item['liveChatSponsorshipsGiftPurchaseAnnouncementRenderer'];
    if (text is Map) {
      emit(ChatEvent(platform: platform, id: '${text['id']}', sender: _user(text), message: _text(text['message'])));
    } else if (paid is Map) {
      final amount = _text(paid['purchaseAmountText']);
      final msg = _text(paid['message']);
      final u = _user(paid);
      emit(GiftEvent(
        platform: platform,
        sender: u,
        giftId: 2,
        giftName: 'Super Chat',
        coinValue: max(1, _money(amount)),
        repeatCount: 1,
        streakable: false,
        streakEnded: true,
        amountText: amount,
        message: msg.isEmpty ? null : msg,
      ));
      if (msg.isNotEmpty) emit(ChatEvent(platform: platform, id: '${paid['id']}-msg', sender: u, message: msg));
    } else if (sticker is Map) {
      final amount = _text(sticker['purchaseAmountText']);
      emit(GiftEvent(
        platform: platform,
        sender: _user(sticker),
        giftId: 3,
        giftName: 'Super Sticker',
        coinValue: max(1, _money(amount)),
        repeatCount: 1,
        streakable: false,
        streakEnded: true,
        amountText: amount,
      ));
    } else if (membership is Map) {
      final head = _text(membership['headerPrimaryText']);
      emit(SubscribeEvent(
        platform: platform,
        sender: _user(membership),
        label: head.isEmpty ? 'became a member' : head[0].toLowerCase() + head.substring(1),
      ));
    } else if (giftBuy is Map) {
      final h = (giftBuy['header'] as Map?)?['liveChatSponsorshipsHeaderRenderer'] as Map? ?? const {};
      final txt = _text(h['primaryText']); // "Gifted 5 Channel memberships"
      final n = int.tryParse(RegExp(r'\d+').firstMatch(txt)?[0] ?? '1') ?? 1;
      final name = _text(h['authorName']).replaceFirst('@', '');
      emit(GiftEvent(
        platform: platform,
        sender: LiveUser(id: name, username: name, displayName: name),
        giftId: 4,
        giftName: '$n gifted memberships',
        coinValue: 500,
        repeatCount: n,
        streakable: false,
        streakEnded: true,
        amountText: txt.isEmpty ? '$n memberships' : txt,
      ));
    }
  }

  @override
  Future<void> closeSession() async {
    _viewerTimer?.cancel();
  }

  @override
  Future<void> dispose() async {
    await super.dispose();
    _http.close();
  }
}
