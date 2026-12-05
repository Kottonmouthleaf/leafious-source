import 'dart:math';

import '../core/live_event.dart';

// ---------------------------------------------------------------- Goals ----

enum GoalMetric { likes, follows, coins, shares, gifts, joins, viewers, subs, superfans, custom }

extension GoalMetricInfo on GoalMetric {
  String get label => switch (this) {
        GoalMetric.likes => 'Likes',
        GoalMetric.follows => 'Follows',
        GoalMetric.coins => 'Coins',
        GoalMetric.shares => 'Shares',
        GoalMetric.gifts => 'Gifts',
        GoalMetric.joins => 'Joins',
        GoalMetric.viewers => 'Viewers',
        GoalMetric.subs => 'Subs / members',
        GoalMetric.superfans => 'Superfans',
        GoalMetric.custom => 'Custom (actions add to it)',
      };
  String get emoji => switch (this) {
        GoalMetric.likes => '❤️',
        GoalMetric.follows => '➕',
        GoalMetric.coins => '🪙',
        GoalMetric.shares => '🔁',
        GoalMetric.gifts => '🎁',
        GoalMetric.joins => '👋',
        GoalMetric.viewers => '👀',
        GoalMetric.subs => '⭐',
        GoalMetric.superfans => '💎',
        GoalMetric.custom => '🎯',
      };
}

class Goal {
  Goal({String? id, required this.title, required this.metric, required this.target})
      : id = id ?? 'g${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_n++}';
  static int _n = 0;
  final String id;
  String title;
  GoalMetric metric;
  int target;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'metric': metric.name, 'target': target};
  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        id: j['id'] as String?,
        title: j['title'] as String? ?? 'Goal',
        metric: GoalMetric.values.asNameMap()[j['metric']] ?? GoalMetric.likes,
        target: (j['target'] as num?)?.toInt() ?? 100,
      );

  /// Older versions could give several goals the same id; make them unique.
  static List<Goal> dedupe(List<Goal> goals) {
    final seen = <String>{};
    return [for (final g in goals) seen.add(g.id) ? g : Goal(title: g.title, metric: g.metric, target: g.target)];
  }

  static List<Goal> defaults() => [
        Goal(title: 'Like goal', metric: GoalMetric.likes, target: 10000),
        Goal(title: 'Follower goal', metric: GoalMetric.follows, target: 25),
        Goal(title: 'Coin goal', metric: GoalMetric.coins, target: 1000),
      ];
}

// ------------------------------------------------------- Viewers/points ----

class PointsSettings {
  PointsSettings({
    this.enabled = true,
    this.perChat = 1,
    this.per100Likes = 5,
    this.perCoin = 2,
    this.perFollow = 25,
    this.perShare = 10,
  });
  bool enabled;
  int perChat;
  int per100Likes;
  int perCoin;
  int perFollow;
  int perShare;

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'perChat': perChat,
        'per100Likes': per100Likes,
        'perCoin': perCoin,
        'perFollow': perFollow,
        'perShare': perShare,
      };
  factory PointsSettings.fromJson(Map<String, dynamic> j) => PointsSettings(
        enabled: j['enabled'] as bool? ?? true,
        perChat: (j['perChat'] as num?)?.toInt() ?? 1,
        per100Likes: (j['per100Likes'] as num?)?.toInt() ?? 5,
        perCoin: (j['perCoin'] as num?)?.toInt() ?? 2,
        perFollow: (j['perFollow'] as num?)?.toInt() ?? 25,
        perShare: (j['perShare'] as num?)?.toInt() ?? 10,
      );
}

class ViewerRecord {
  ViewerRecord({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.points = 0,
    this.coins = 0,
    this.likes = 0,
    this.chats = 0,
    this.gifts = 0,
    DateTime? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.now();

  final String id;
  String username;
  String displayName;
  String? avatarUrl;
  int points;
  int coins;
  int likes;
  int chats;
  int gifts;
  DateTime lastSeen;
  DateTime? lastChatPoints;
  int likeRemainder = 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'u': username,
        'n': displayName,
        'a': avatarUrl,
        'p': points,
        'c': coins,
        'l': likes,
        'm': chats,
        'g': gifts,
        's': lastSeen.millisecondsSinceEpoch,
      };
  factory ViewerRecord.fromJson(Map<String, dynamic> j) => ViewerRecord(
        id: '${j['id']}',
        username: j['u'] as String? ?? '',
        displayName: j['n'] as String? ?? '',
        avatarUrl: j['a'] as String?,
        points: (j['p'] as num?)?.toInt() ?? 0,
        coins: (j['c'] as num?)?.toInt() ?? 0,
        likes: (j['l'] as num?)?.toInt() ?? 0,
        chats: (j['m'] as num?)?.toInt() ?? 0,
        gifts: (j['g'] as num?)?.toInt() ?? 0,
        lastSeen: DateTime.fromMillisecondsSinceEpoch((j['s'] as num?)?.toInt() ?? 0),
      );
}

/// Tracks every viewer across streams and awards loyalty points.
class ViewerBook {
  final Map<String, ViewerRecord> byId = {};
  PointsSettings settings = PointsSettings();
  bool dirty = false;

  /// TikTok keeps plain ids (compatible with saved data); others are "platform:id".
  static String keyOf(PlatformId p, String id) => p == PlatformId.tiktok ? id : '${p.name}:$id';

  ViewerRecord touch(LiveUser u, [PlatformId platform = PlatformId.tiktok]) {
    final key = keyOf(platform, u.id);
    final r = byId.putIfAbsent(key, () => ViewerRecord(id: key, username: u.username, displayName: u.displayName));
    r
      ..username = u.username
      ..displayName = u.displayName
      ..avatarUrl = u.avatarUrl ?? r.avatarUrl
      ..lastSeen = DateTime.now();
    dirty = true;
    return r;
  }

  void record(LiveEvent e) {
    final u = e.user;
    if (u == null || u.id == '0') return;
    final r = touch(u, e.platform);
    final s = settings;
    switch (e) {
      case ChatEvent():
        r.chats++;
        // Points for chatting at most once a minute, so spam doesn't pay.
        final now = DateTime.now();
        if (s.enabled && (r.lastChatPoints == null || now.difference(r.lastChatPoints!).inSeconds >= 60)) {
          r.points += s.perChat;
          r.lastChatPoints = now;
        }
      case final GiftEvent g when g.isFinal:
        r.gifts++;
        r.coins += g.totalCoins;
        if (s.enabled) r.points += g.totalCoins * s.perCoin;
      case final LikeEvent l:
        r.likes += l.count;
        r.likeRemainder += l.count;
        if (s.enabled && r.likeRemainder >= 100) {
          r.points += (r.likeRemainder ~/ 100) * s.per100Likes;
          r.likeRemainder %= 100;
        }
      case FollowEvent():
        if (s.enabled) r.points += s.perFollow;
      case ShareEvent():
        if (s.enabled) r.points += s.perShare;
      default:
        break;
    }
  }

  void addPoints(LiveUser u, int amount, [PlatformId platform = PlatformId.tiktok]) {
    final r = touch(u, platform);
    r.points = max(0, r.points + amount);
  }

  int pointsOf(String key) => byId[key]?.points ?? 0;

  /// Platform a record belongs to (for badges on the leaderboard).
  static PlatformId platformOf(String key) {
    final i = key.indexOf(':');
    if (i < 0) return PlatformId.tiktok;
    return PlatformId.values.asNameMap()[key.substring(0, i)] ?? PlatformId.tiktok;
  }

  List<ViewerRecord> top({int limit = 50, String by = 'points'}) {
    final list = byId.values.toList();
    int key(ViewerRecord r) => switch (by) { 'coins' => r.coins, 'likes' => r.likes, 'chats' => r.chats, _ => r.points };
    list.sort((a, b) => key(b).compareTo(key(a)));
    return list.take(limit).toList();
  }

  List<Map<String, dynamic>> toJson() {
    final list = byId.values.toList()..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
    return list.take(5000).map((r) => r.toJson()).toList();
  }

  void load(List<dynamic> json) {
    byId.clear();
    for (final j in json) {
      final r = ViewerRecord.fromJson(j as Map<String, dynamic>);
      byId[r.id] = r;
    }
  }
}

// ------------------------------------------------------------ Giveaway ----

class Giveaway {
  String keyword = '!join';
  bool followersOnly = false;
  bool open = false;
  final Map<String, LiveUser> entries = {};
  LiveUser? winner;

  /// Returns true when a new entry was added.
  bool consider(ChatEvent e) {
    if (!open) return false;
    final msg = e.message.trim().toLowerCase();
    final kw = keyword.trim().toLowerCase();
    if (kw.isEmpty || !(msg == kw || msg.startsWith('$kw '))) return false;
    if (followersOnly && !e.sender.isFollower) return false;
    if (entries.containsKey(e.sender.id)) return false;
    entries[e.sender.id] = e.sender;
    return true;
  }

  LiveUser? draw() {
    if (entries.isEmpty) return null;
    final list = entries.values.toList();
    winner = list[Random().nextInt(list.length)];
    return winner;
  }

  void reset() {
    entries.clear();
    winner = null;
  }
}
