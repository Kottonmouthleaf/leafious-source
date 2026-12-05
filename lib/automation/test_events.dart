import '../core/live_event.dart';
import 'rule.dart';

/// Fake events for testing, shared by the 🧪 Simulate menu (Test Lab) and the
/// ▶ Test button in the action builder, so both behave the same way.
class TestEvents {
  static LiveUser tester({Audience role = Audience.everyone}) => LiveUser(
        id: '42',
        username: 'test_viewer',
        displayName: 'Test Viewer',
        isFollower: true,
        isSubscriber: role == Audience.subscribers || role == Audience.moderators,
        isModerator: role == Audience.moderators,
      );

  static GiftEvent gift(String name, int coins, {int count = 1, PlatformId p = PlatformId.tiktok, LiveUser? by}) => GiftEvent(
        platform: p,
        sender: by ?? tester(),
        giftId: name.hashCode & 0xffff,
        giftName: name,
        coinValue: coins,
        repeatCount: count,
        streakable: false,
        streakEnded: true,
      );

  /// The menu items of the 🧪 Simulate menu.
  static const menu = <(String, String)>[
    ('chat', 'Test: chat "!hello"'),
    ('gift', 'Test: Rose (1 coin)'),
    ('midgift', 'Test: Hand Heart x2 (200 coins)'),
    ('biggift', 'Test: huge gift (1000 coins)'),
    ('twitch', 'Test: Twitch chat'),
    ('superchat', 'Test: YouTube Super Chat \$5'),
    ('volts', 'Test: Velora 250 Volts'),
    ('raid', 'Test: Kick raid (87 viewers)'),
    ('follow', 'Test: follow'),
    ('share', 'Test: share'),
    ('sub', 'Test: subscriber'),
    ('like', 'Test: 15 likes'),
  ];

  static LiveEvent byKey(String key, {int likesSoFar = 0}) {
    const p = PlatformId.tiktok;
    final t = tester();
    return switch (key) {
      'chat' => ChatEvent(platform: p, sender: t, message: '!hello from the simulator'),
      'gift' => gift('Rose', 1),
      'biggift' => gift('Galaxy', 1000),
      'midgift' => gift('Hand Heart', 100, count: 2),
      'twitch' => ChatEvent(
          platform: PlatformId.twitch,
          sender: const LiveUser(id: 't1', username: 'twitchfan', displayName: 'TwitchFan', color: '#FF7F50', isSubscriber: true),
          message: 'hi from Twitch! how long have you been streaming?',
          id: 'sim${DateTime.now().microsecondsSinceEpoch}'),
      'superchat' => GiftEvent(
          platform: PlatformId.youtube,
          sender: const LiveUser(id: 'y1', username: 'YouTuber', displayName: 'YouTuber'),
          giftId: 2,
          giftName: 'Super Chat',
          coinValue: 500,
          repeatCount: 1,
          streakable: false,
          streakEnded: true,
          amountText: '\$5.00',
          message: 'Love the stream!'),
      'volts' => GiftEvent(
          platform: PlatformId.velora,
          sender: const LiveUser(id: 'v1', username: 'goldrush', displayName: 'GoldRush'),
          giftId: 3,
          giftName: 'Volts',
          coinValue: 1,
          repeatCount: 250,
          streakable: false,
          streakEnded: true,
          amountText: '250 Volts',
          message: 'Velora in the house!'),
      'raid' => RaidEvent(
          platform: PlatformId.kick,
          sender: const LiveUser(id: 'k1', username: 'kickstreamer', displayName: 'KickStreamer'),
          viewers: 87),
      'follow' => FollowEvent(platform: p, sender: t),
      'share' => ShareEvent(platform: p, sender: t),
      'sub' => SubscribeEvent(platform: p, sender: t, label: 'Subscriber'),
      _ => LikeEvent(platform: p, sender: t, count: 15, totalLikes: likesSoFar + 15),
    };
  }

  /// An event that sets off [t] (for the ▶ Test button).
  static LiveEvent forTrigger(Trigger t, {int likesSoFar = 0, Audience role = Audience.everyone}) {
    final p = t.platforms.isNotEmpty ? t.platforms.first : PlatformId.tiktok;
    final who = tester(role: role);
    return switch (t.type) {
      TriggerType.chatCommand =>
        ChatEvent(platform: p, sender: who, message: '!${t.commands.isEmpty ? 'test' : t.commands.first} @friend test'),
      TriggerType.chatKeyword => ChatEvent(platform: p, sender: who, message: 'test message with ${t.text}'),
      TriggerType.anyChat => ChatEvent(platform: p, sender: who, message: 'Hello from the test button!'),
      TriggerType.specificGift => gift(t.text.trim().isEmpty ? 'Rose' : t.text.trim(), 1, p: p, by: who),
      TriggerType.giftMinCoins => gift('Test gift', t.number <= 0 ? 1 : t.number, p: p, by: who),
      TriggerType.anyGift => gift('Rose', 1, count: 5, p: p, by: who),
      TriggerType.follow => FollowEvent(platform: p, sender: who),
      TriggerType.share => ShareEvent(platform: p, sender: who),
      TriggerType.join => JoinEvent(platform: p, sender: who),
      TriggerType.subscribe => SubscribeEvent(platform: p, sender: who, label: 'Subscriber'),
      TriggerType.likeMilestone =>
        LikeEvent(platform: p, sender: who, count: t.number <= 0 ? 15 : t.number, totalLikes: (t.number <= 0 ? 15 : t.number)),
      TriggerType.viewerMilestone => ViewerCountEvent(platform: p, viewers: t.number <= 0 ? 10 : t.number),
      TriggerType.raid => RaidEvent(platform: p, sender: who, viewers: 25),
      TriggerType.tip => gift('Tip', t.number <= 0 ? 5 : t.number, p: p, by: who),
      _ => ChatEvent(platform: p, sender: who, message: 'test'),
    };
  }
}
