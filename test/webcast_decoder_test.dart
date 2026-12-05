import 'dart:io' show gzip;

import 'package:flutter_test/flutter_test.dart';
import 'package:leafious/automation/automation_engine.dart';
import 'package:leafious/automation/rule.dart';
import 'package:leafious/core/live_event.dart';
import 'package:leafious/features/community.dart';
import 'package:leafious/moderation/word_filter.dart';
import 'package:leafious/platforms/tiktok/proto/proto_reader.dart';
import 'package:leafious/platforms/tiktok/proto/proto_writer.dart';
import 'package:leafious/platforms/tiktok/webcast_decoder.dart';

ProtoWriter user({int id = 7, String uniqueId = 'viewer1', String nick = 'Viewer One', int follow = 1}) =>
    ProtoWriter()
      ..varint(F.userId, id)
      ..string(F.userNickname, nick)
      ..message(F.userAvatarThumb, ProtoWriter()..string(F.imageUrlList, 'https://img/a.jpg'))
      ..message(F.userFollowInfo, ProtoWriter()..varint(F.followInfoStatus, follow))
      ..string(F.userUniqueId, uniqueId);

ProtoWriter entry(String method, ProtoWriter payload) =>
    ProtoWriter()
      ..string(F.msgMethod, method)
      ..message(F.msgPayload, payload);

void main() {
  const decoder = WebcastDecoder();

  test('varints, negatives and nested messages round-trip', () {
    final bytes = (ProtoWriter()
          ..varint(1, 300)
          ..varint(2, -5)
          ..varint(3, 7365432109876543210)
          ..string(4, 'héllo')
          ..message(5, ProtoWriter()..varint(1, 9)))
        .toBytes();
    final m = ProtoMessage.decode(bytes);
    expect(m.int64(1), 300);
    expect(m.int64(2), -5);
    expect(m.int64(3), 7365432109876543210);
    expect(m.str(4), 'héllo');
    expect(m.msg(5)!.int64(1), 9);
  });

  test('decodes a bare WebcastResponse (relay format)', () {
    final resp = ProtoWriter()
      ..message(F.respMessages, entry('WebcastChatMessage', ProtoWriter()..message(F.chatUser, user())..string(F.chatContent, 'hi!')))
      ..message(
          F.respMessages,
          entry(
              'WebcastGiftMessage',
              ProtoWriter()
                ..varint(F.giftId, 5655)
                ..varint(F.giftRepeatCount, 3)
                ..message(F.giftUser, user())
                ..varint(F.giftRepeatEnd, 1)
                ..message(F.giftStruct, ProtoWriter()..varint(F.gsType, 1)..varint(F.gsDiamondCount, 1)..string(F.gsName, 'Rose'))))
      ..message(F.respMessages, entry('WebcastLikeMessage', ProtoWriter()..varint(F.likeCount, 5)..varint(F.likeTotal, 1200)..message(F.likeUser, user())))
      ..message(F.respMessages, entry('WebcastRoomUserSeqMessage', ProtoWriter()..varint(F.seqViewerCount, 321)))
      ..message(
          F.respMessages,
          entry(
              'WebcastSocialMessage',
              ProtoWriter()
                ..message(F.common, ProtoWriter()..message(F.commonDisplayText, ProtoWriter()..string(F.textKey, 'pm_main_follow_message_viewer_2')))
                ..message(F.socialUser, user())))
      ..message(F.respMessages, entry('WebcastControlMessage', ProtoWriter()..varint(F.controlAction, 3)))
      ..string(F.respCursor, 'abc');

    final out = decoder.decodeFrame(resp.toBytes());
    final types = out.events.map((e) => e.runtimeType).toList();
    expect(types, [ChatEvent, GiftEvent, LikeEvent, ViewerCountEvent, FollowEvent, StreamEndEvent]);

    final chat = out.events[0] as ChatEvent;
    expect(chat.message, 'hi!');
    expect(chat.sender.username, 'viewer1');
    expect(chat.sender.displayName, 'Viewer One');
    expect(chat.sender.isFollower, isTrue);
    expect(chat.sender.avatarUrl, 'https://img/a.jpg');

    final gift = out.events[1] as GiftEvent;
    expect(gift.giftName, 'Rose');
    expect(gift.totalCoins, 3);
    expect(gift.isFinal, isTrue);

    expect((out.events[2] as LikeEvent).totalLikes, 1200);
    expect((out.events[3] as ViewerCountEvent).viewers, 321);
  });

  test('decodes a gzipped PushFrame (direct TikTok format)', () {
    final resp = ProtoWriter()
      ..message(F.respMessages, entry('WebcastChatMessage', ProtoWriter()..message(F.chatUser, user())..string(F.chatContent, 'yo')))
      ..string(F.respInternalExt, 'ext')
      ..boolean(F.respNeedsAck, true);
    final frame = ProtoWriter()
      ..varint(F.frameSeqId, 1)
      ..varint(F.frameLogId, 99)
      ..string(F.framePayloadEncoding, 'pb')
      ..string(F.framePayloadType, 'msg')
      ..bytes(F.framePayload, gzip.encode(resp.toBytes()));

    final out = decoder.decodeFrame(frame.toBytes());
    expect(out.frame?.logId, 99);
    expect(out.response?.needsAck, isTrue);
    expect(out.response?.internalExt, 'ext');
    expect((out.events.single as ChatEvent).message, 'yo');
  });

  test('garbage and unknown messages never throw', () {
    expect(decoder.decodeFrame([0xff, 0xff, 0xff]).events, isEmpty);
    final resp = ProtoWriter()..message(F.respMessages, entry('WebcastBrandNewMessage', ProtoWriter()..varint(1, 1)));
    expect(decoder.decodeFrame(resp.toBytes()).events.single, isA<RawEvent>());
  });

  test('automation: command, coin threshold, like milestone, cooldown', () async {
    final engine = AutomationEngine();
    final fired = <String>[];
    engine.alerts.listen((a) => fired.add(a.text));
    engine.rules = [
      Rule(
        name: 'cmd',
        trigger: const Trigger(type: TriggerType.chatCommand, text: 'dice'),
        actions: const [RuleAction(type: ActionType.showAlert, text: '{user} rolled {args}')],
        cooldownSeconds: 60,
        perUserCooldown: true,
      ),
      Rule(
        name: 'big',
        trigger: const Trigger(type: TriggerType.giftMinCoins, number: 100),
        actions: const [RuleAction(type: ActionType.showAlert, text: '{gift} {coins}')],
      ),
      Rule(
        name: 'likes',
        trigger: const Trigger(type: TriggerType.likeMilestone, number: 1000),
        actions: const [RuleAction(type: ActionType.showAlert, text: 'likes {milestone}')],
      ),
    ];
    const u = LiveUser(id: '1', username: 'bob', displayName: 'Bob');
    engine.handle(ChatEvent(platform: PlatformId.tiktok, sender: u, message: '!dice 2d6'));
    engine.handle(ChatEvent(platform: PlatformId.tiktok, sender: u, message: '!dice again')); // cooldown
    engine.handle(ChatEvent(platform: PlatformId.tiktok, sender: u, message: '!dicey')); // not the command
    GiftEvent g(int coins, {bool end = true}) => GiftEvent(
        platform: PlatformId.tiktok, sender: u, giftId: 1, giftName: 'Lion', coinValue: coins,
        repeatCount: 1, streakable: true, streakEnded: end);
    engine.handle(g(500, end: false)); // streak still running → ignored
    engine.handle(g(500));
    engine.handle(g(5));
    engine.handle(LikeEvent(platform: PlatformId.tiktok, sender: u, count: 10, totalLikes: 990));
    engine.handle(LikeEvent(platform: PlatformId.tiktok, sender: u, count: 20, totalLikes: 1010));
    engine.handle(LikeEvent(platform: PlatformId.tiktok, sender: u, count: 20, totalLikes: 1030));
    await Future<void>.delayed(Duration.zero);
    expect(fired, ['bob rolled 2d6', 'Lion 500', 'likes 1000']);
    await engine.dispose();
  });

  test('word filter catches spacing and leetspeak', () {
    final f = WordFilter()..terms = ['spam'];
    ChatEvent c(String m) => ChatEvent(platform: PlatformId.tiktok, sender: LiveUser.unknown, message: m);
    expect(f.check(c('this is SPAM')), 'spam');
    expect(f.check(c('s p 4 m here')), 'spam');
    expect(f.check(c('5pam')), 'spam');
    expect(f.check(c('spammer')), isNull);
    expect(f.check(c('fine message')), isNull);
  });

  test('points, giveaway and timer actions', () {
    final book = ViewerBook();
    const u = LiveUser(id: '9', username: 'amy', displayName: 'Amy', isFollower: true);
    book.record(ChatEvent(platform: PlatformId.tiktok, sender: u, message: 'hi'));
    book.record(ChatEvent(platform: PlatformId.tiktok, sender: u, message: 'again')); // within 60s: no extra point
    book.record(GiftEvent(platform: PlatformId.tiktok, sender: u, giftId: 1, giftName: 'Rose', coinValue: 1,
        repeatCount: 10, streakable: false, streakEnded: true));
    book.record(LikeEvent(platform: PlatformId.tiktok, sender: u, count: 250, totalLikes: 250));
    // 1 chat + 10 coins*2 + 2*(100 likes)*5
    expect(book.pointsOf('9'), 1 + 20 + 10);

    final g = Giveaway()..open = true;
    expect(g.consider(ChatEvent(platform: PlatformId.tiktok, sender: u, message: '!join')), isTrue);
    expect(g.consider(ChatEvent(platform: PlatformId.tiktok, sender: u, message: '!join')), isFalse);
    expect(g.draw()?.id, '9');

    final engine = AutomationEngine();
    var fired = 0;
    engine.rules = [
      Rule(name: 't', trigger: const Trigger(type: TriggerType.timer, number: 5),
          actions: const [RuleAction(type: ActionType.log, text: 'x')]),
    ];
    engine.activity.listen((_) => fired++);
    final t0 = DateTime(2026, 1, 1, 12);
    engine.tick(now: t0);
    engine.tick(now: t0.add(const Duration(minutes: 4)));
    engine.tick(now: t0.add(const Duration(minutes: 5)));
    return Future<void>.delayed(Duration.zero).then((_) => expect(fired, 1));
  });
}
