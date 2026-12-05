import 'dart:io' show gzip;
import 'dart:typed_data';

import 'dart:convert' show base64Encode;

import '../../core/app_log.dart';
import '../../core/live_event.dart';
import 'proto/proto_reader.dart';

/// Field numbers for TikTok's Webcast protobuf schema.
///
/// Cross-checked (Dec 2026) against the open-source TikTok LIVE libraries
/// (TikTok-Live-Connector, TikTokLiveJava, PirateTok live-go). If TikTok renumbers
/// a field, fix it HERE only.
abstract final class WebcastFields {
  // WebcastPushFrame (outer WebSocket frame)
  static const frameSeqId = 1, frameLogId = 2, frameHeaders = 5,
      framePayloadEncoding = 6, framePayloadType = 7, framePayload = 8;

  // WebcastResponse / ProtoMessageFetchResult
  static const respMessages = 1, respCursor = 2, respFetchInterval = 3,
      respNow = 4, respInternalExt = 5, respRouteParams = 7,
      respHeartbeatMs = 8, respNeedsAck = 9, respPushServer = 10;

  // BaseProtoMessage (one entry in respMessages)
  static const msgMethod = 1, msgPayload = 2;

  // Common header present on every message
  static const common = 1, commonDisplayText = 8, textKey = 1;

  // User
  static const userId = 1, userNickname = 3, userAvatarThumb = 9,
      userFollowInfo = 22, userUniqueId = 38;
  static const imageUrlList = 1;
  static const followInfoStatus = 3; // 0 none, 1 follower, 2 friend

  // WebcastChatMessage
  static const chatUser = 2, chatContent = 3;

  // WebcastGiftMessage
  static const giftId = 2, giftRepeatCount = 5, giftUser = 7,
      giftRepeatEnd = 9, giftStruct = 15;
  // GiftStruct
  static const gsImage = 1, gsType = 11, gsDiamondCount = 12, gsName = 16;

  // WebcastLikeMessage
  static const likeCount = 2, likeTotal = 3, likeUser = 5;

  // WebcastMemberMessage
  static const memberUser = 2, memberAction = 10;

  // WebcastSocialMessage
  static const socialUser = 2, socialAction = 4;

  // WebcastRoomUserSeqMessage
  static const seqViewerCount = 3;

  // WebcastControlMessage
  static const controlAction = 2;

  // WebcastSubNotifyMessage
  static const subUser = 2, subMonth = 4;
}

typedef F = WebcastFields;

class PushFrame {
  PushFrame({
    required this.seqId,
    required this.logId,
    required this.payloadEncoding,
    required this.payloadType,
    required this.payload,
    required this.headers,
  });
  final int seqId;
  final int logId;
  final String payloadEncoding;
  final String payloadType;
  final Uint8List payload;
  final Map<String, String> headers;
}

class WebcastMessage {
  WebcastMessage(this.method, this.payload);
  final String method;
  final Uint8List payload;
}

class WebcastResponse {
  WebcastResponse({
    required this.messages,
    required this.cursor,
    required this.internalExt,
    required this.needsAck,
    required this.routeParams,
    required this.pushServer,
    required this.heartbeatMs,
  });
  final List<WebcastMessage> messages;
  final String cursor;
  final String internalExt;
  final bool needsAck;
  final Map<String, String> routeParams;
  final String pushServer;
  final int heartbeatMs;
}

/// Result of decoding one binary WebSocket frame.
class DecodedFrame {
  DecodedFrame({this.frame, this.response, this.events = const []});
  final PushFrame? frame;
  final WebcastResponse? response;
  final List<LiveEvent> events;
}

class WebcastDecoder {
  const WebcastDecoder({this.platform = PlatformId.tiktok});
  final PlatformId platform;

  static final RegExp _methodName = RegExp(r'^[A-Za-z][A-Za-z0-9_]{2,80}$');

  /// Decode a binary frame. Accepts either a full [PushFrame] (direct TikTok
  /// socket) or a bare [WebcastResponse] (what relay servers often send).
  DecodedFrame decodeFrame(List<int> raw) {
    final data = _maybeGunzip(raw);

    // 1) Bare WebcastResponse? Its field 1 is a repeated *message* whose own
    //    field 1 is a method name like "WebcastChatMessage". A PushFrame's
    //    field 1 is a varint, so it never passes this check.
    final asResp = _tryResponse(data);
    if (asResp != null && asResp.messages.isNotEmpty) {
      return DecodedFrame(response: asResp, events: decodeMessages(asResp.messages));
    }

    // 2) PushFrame wrapping a (possibly gzipped) WebcastResponse.
    final m = ProtoMessage.tryDecode(data);
    if (m == null) return DecodedFrame();
    final headers = <String, String>{
      for (final h in m.msgs(F.frameHeaders)) h.str(1): h.str(2),
    };
    final frame = PushFrame(
      seqId: m.int64(F.frameSeqId),
      logId: m.int64(F.frameLogId),
      payloadEncoding: m.str(F.framePayloadEncoding),
      payloadType: m.str(F.framePayloadType),
      payload: m.bytes(F.framePayload) ?? Uint8List(0),
      headers: headers,
    );
    if (frame.payloadType == 'msg' && frame.payload.isNotEmpty) {
      final resp = _tryResponse(_maybeGunzip(frame.payload));
      if (resp != null) {
        return DecodedFrame(frame: frame, response: resp, events: decodeMessages(resp.messages));
      }
    }
    if (frame.payloadType.isNotEmpty) return DecodedFrame(frame: frame); // ack/hb etc.

    // 3) Unknown wrapper (e.g. a relay envelope): probe nested fields for an
    //    embedded WebcastResponse so a wrapper change doesn't silently break us.
    for (final inner in m.allBytes()) {
      final resp = _tryResponse(_maybeGunzip(inner));
      if (resp != null && resp.messages.isNotEmpty) {
        return DecodedFrame(response: resp, events: decodeMessages(resp.messages));
      }
    }
    return DecodedFrame();
  }

  WebcastResponse? _tryResponse(Uint8List data) {
    final m = ProtoMessage.tryDecode(data);
    if (m == null) return null;
    final msgs = <WebcastMessage>[];
    for (final entry in m.msgs(F.respMessages)) {
      final method = entry.str(F.msgMethod);
      if (!_methodName.hasMatch(method)) return null;
      msgs.add(WebcastMessage(method, entry.bytes(F.msgPayload) ?? Uint8List(0)));
    }
    return WebcastResponse(
      messages: msgs,
      cursor: m.str(F.respCursor),
      internalExt: m.str(F.respInternalExt),
      needsAck: m.boolean(F.respNeedsAck),
      routeParams: m.stringMap(F.respRouteParams),
      pushServer: m.str(F.respPushServer),
      heartbeatMs: m.int64(F.respHeartbeatMs),
    );
  }

  List<LiveEvent> decodeMessages(List<WebcastMessage> messages) {
    final out = <LiveEvent>[];
    for (final msg in messages) {
      final e = decodeMessage(msg.method, msg.payload);
      if (e != null) out.add(e);
    }
    return out;
  }

  /// Translate one TikTok message into a normalised [LiveEvent].
  LiveEvent? decodeMessage(String method, Uint8List payload) {
    final m = ProtoMessage.tryDecode(payload);
    if (m == null) return RawEvent(platform: platform, name: '$method (undecodable)');

    switch (method) {
      case 'WebcastChatMessage':
        final sender = _user(m.msg(F.chatUser));
        if (sender.username.isEmpty && sender.id != '0' && _namelessLogged < 3) {
          _namelessLogged++;
          AppLog.i('tiktok: chat without a name (sample $_namelessLogged): ${base64Encode(payload.length > 3000 ? payload.sublist(0, 3000) : payload)}');
        }
        return ChatEvent(
          platform: platform,
          sender: sender,
          message: m.str(F.chatContent),
        );

      case 'WebcastGiftMessage':
        final gs = m.msg(F.giftStruct);
        final repeat = m.int64(F.giftRepeatCount);
        return GiftEvent(
          platform: platform,
          sender: _user(m.msg(F.giftUser)),
          giftId: m.int64(F.giftId),
          giftName: gs?.str(F.gsName, 'Gift') ?? 'Gift',
          coinValue: gs?.int64(F.gsDiamondCount) ?? 0,
          repeatCount: repeat <= 0 ? 1 : repeat,
          streakable: (gs?.int64(F.gsType) ?? 0) == 1,
          streakEnded: m.boolean(F.giftRepeatEnd),
          giftImageUrl: _firstUrl(gs?.msg(F.gsImage)),
        );

      case 'WebcastLikeMessage':
        return LikeEvent(
          platform: platform,
          sender: _user(m.msg(F.likeUser)),
          count: m.int64(F.likeCount),
          totalLikes: m.int64(F.likeTotal),
        );

      case 'WebcastMemberMessage':
        // action 1 = joined. Other actions (e.g. made admin) kept as raw.
        final memberAction = m.int64(F.memberAction, 1);
        if (memberAction == 1 || memberAction == 0) {
          return JoinEvent(platform: platform, sender: _user(m.msg(F.memberUser)));
        }
        return RawEvent(platform: platform, name: '$method action=$memberAction');

      case 'WebcastSocialMessage':
        final user = _user(m.msg(F.socialUser));
        final key = m.msg(F.common)?.msg(F.commonDisplayText)?.str(F.textKey) ?? '';
        final socialAction = m.int64(F.socialAction);
        if (key.contains('follow') || (key.isEmpty && socialAction == 1)) {
          return FollowEvent(platform: platform, sender: user);
        }
        if (key.contains('share') || (key.isEmpty && socialAction == 3)) {
          return ShareEvent(platform: platform, sender: user);
        }
        return RawEvent(platform: platform, name: '$method $key');

      case 'WebcastRoomUserSeqMessage':
        return ViewerCountEvent(platform: platform, viewers: m.int64(F.seqViewerCount));

      case 'WebcastSubNotifyMessage':
        final months = m.int64(F.subMonth);
        return SubscribeEvent(
          platform: platform,
          sender: _user(m.msg(F.subUser)),
          months: months <= 0 ? 1 : months,
        );

      case 'WebcastControlMessage':
        final controlAction = m.int64(F.controlAction);
        if (controlAction == 3) return StreamEndEvent(platform: platform, reason: 'ended by host');
        return RawEvent(platform: platform, name: '$method action=$controlAction');

      default:
        return RawEvent(platform: platform, name: method);
    }
  }

  /// Names we've seen this session, by TikTok user id. TikTok sometimes sends
  /// a chat message with only the user's id; this fills the name back in.
  static final Map<String, LiveUser> _known = {};
  static int _namelessLogged = 0;

  LiveUser _user(ProtoMessage? u) {
    if (u == null) return LiveUser.unknown;
    final id = '${u.int64(F.userId)}';
    final uniqueId = u.str(F.userUniqueId);
    final nickname = u.str(F.userNickname);
    final followStatus = u.msg(F.userFollowInfo)?.int64(F.followInfoStatus) ?? 0;
    final avatar = _firstUrl(u.msg(F.userAvatarThumb));
    if (uniqueId.isEmpty && nickname.isEmpty) {
      final k = _known[id];
      if (k != null) return k;
      return LiveUser(id: id, username: '', displayName: 'Viewer', avatarUrl: avatar, isFollower: followStatus >= 1);
    }
    final user = LiveUser(
      id: id,
      username: uniqueId.isNotEmpty ? uniqueId : nickname,
      displayName: nickname.isNotEmpty ? nickname : uniqueId,
      avatarUrl: avatar,
      isFollower: followStatus >= 1,
    );
    if (id != '0') {
      if (_known.length > 20000) _known.clear();
      _known[id] = user;
    }
    return user;
  }

  String? _firstUrl(ProtoMessage? image) {
    final urls = image?.strs(F.imageUrlList) ?? const [];
    return urls.isEmpty ? null : urls.first;
  }

  static Uint8List _maybeGunzip(List<int> raw) {
    final b = raw is Uint8List ? raw : Uint8List.fromList(raw);
    if (b.length > 2 && b[0] == 0x1f && b[1] == 0x8b) {
      try {
        return Uint8List.fromList(gzip.decode(b));
      } catch (_) {
        return b;
      }
    }
    return b;
  }
}
