/// Platform-agnostic event model.
///
/// Every platform connector (TikTok today; YouTube, Twitch, Kick later)
/// translates its own wire format into these types, so the automation
/// engine, moderation filters and UI never need to know where an event
/// came from beyond the [LiveEvent.platform] tag.
library;

enum PlatformId { tiktok, youtube, twitch, kick, velora }

extension PlatformIdLabel on PlatformId {
  String get label => switch (this) {
        PlatformId.tiktok => 'TikTok',
        PlatformId.youtube => 'YouTube',
        PlatformId.twitch => 'Twitch',
        PlatformId.kick => 'Kick',
        PlatformId.velora => 'Velora',
      };

  /// Brand color (ARGB), same palette as ChatLeaf.
  int get colorValue => switch (this) {
        PlatformId.tiktok => 0xFF25F4EE,
        PlatformId.youtube => 0xFFFF0000,
        PlatformId.twitch => 0xFF9146FF,
        PlatformId.kick => 0xFF53FC18,
        PlatformId.velora => 0xFFF5B82E,
      };

  String get emoji => switch (this) {
        PlatformId.tiktok => '🎵',
        PlatformId.youtube => '▶️',
        PlatformId.twitch => '💜',
        PlatformId.kick => '⚡',
        PlatformId.velora => '✨',
      };
}

enum LiveEventType {
  chat,
  gift,
  like,
  follow,
  share,
  join,
  subscribe,
  viewerCount,
  raid,
  roomInfo,
  streamEnd,
  raw,
}

/// A viewer / sender, normalised across platforms.
class LiveUser {
  const LiveUser({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.isFollower = false,
    this.isModerator = false,
    this.isSubscriber = false,
    this.isOwner = false,
    this.color,
  });

  /// Platform-native user id (string so 64-bit ids survive JSON).
  final String id;

  /// Handle, e.g. TikTok `@uniqueId` without the `@`.
  final String username;
  final String displayName;
  final String? avatarUrl;
  final bool isFollower;
  final bool isModerator;
  final bool isSubscriber;
  final bool isOwner;

  /// Name color the viewer picked (Twitch/Kick), e.g. "#FF4500".
  final String? color;

  static const unknown =
      LiveUser(id: '0', username: 'unknown', displayName: 'Unknown');

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'isFollower': isFollower,
        'isModerator': isModerator,
        'isSubscriber': isSubscriber,
        'isOwner': isOwner,
      };
}

sealed class LiveEvent {
  LiveEvent({required this.platform, DateTime? timestamp})
      : timestamp = timestamp ?? DateTime.now();

  final PlatformId platform;
  final DateTime timestamp;

  LiveEventType get type;

  /// The user who caused the event, when there is one.
  LiveUser? get user => null;

  /// Short human-readable line for feeds and logs.
  String get summary;

  /// Values usable in automation templates, e.g. `{user}`, `{coins}`.
  Map<String, String> get templateVars => {
        'platform': platform.label,
        if (user != null) ...{
          'user': user!.username,
          'nickname': user!.displayName,
        },
      };

  Map<String, dynamic> toJson() => {
        'platform': platform.name,
        'type': type.name,
        'timestamp': timestamp.toIso8601String(),
        if (user != null) 'user': user!.toJson(),
        'vars': templateVars,
      };
}

class ChatEvent extends LiveEvent {
  ChatEvent({required super.platform, required this.sender, required this.message, this.id, this.firstMessage = false});
  final LiveUser sender;
  final String message;

  /// Platform message id (used to drop duplicates and deleted messages).
  final String? id;

  /// Viewer's first message ever in this channel (Twitch tells us).
  final bool firstMessage;

  /// Set when a moderator deleted the message on the platform.
  bool deleted = false;

  /// Set by the moderation filter when the message matches a blocked term.
  String? flaggedTerm;

  @override
  LiveEventType get type => LiveEventType.chat;
  @override
  LiveUser get user => sender;
  @override
  String get summary => '${sender.displayName}: $message';
  @override
  Map<String, String> get templateVars => {
        ...super.templateVars,
        'comment': message,
        'message': message,
      };
}

class GiftEvent extends LiveEvent {
  GiftEvent({
    required super.platform,
    required this.sender,
    required this.giftId,
    required this.giftName,
    required this.coinValue,
    required this.repeatCount,
    required this.streakable,
    required this.streakEnded,
    this.giftImageUrl,
    this.amountText,
    this.message,
  });

  /// Shown instead of "N coins" for other platforms, e.g. "500 bits", "\$5.00".
  final String? amountText;

  /// Message attached to a Super Chat / cheer.
  final String? message;

  final LiveUser sender;
  final int giftId;
  final String giftName;

  /// Price of ONE gift in coins/diamonds.
  final int coinValue;
  final int repeatCount;

  /// TikTok combo gifts (e.g. Rose) arrive repeatedly while the streak runs.
  final bool streakable;
  final bool streakEnded;
  final String? giftImageUrl;

  /// True once the gift is final and should fire automations exactly once.
  bool get isFinal => !streakable || streakEnded;
  int get totalCoins => coinValue * repeatCount;

  @override
  LiveEventType get type => LiveEventType.gift;
  @override
  LiveUser get user => sender;
  @override
  String get summary => amountText != null
      ? '${sender.displayName} sent $giftName ($amountText)'
      : '${sender.displayName} sent $giftName x$repeatCount ($totalCoins coins)${isFinal ? '' : ' …'}';
  @override
  Map<String, String> get templateVars => {
        ...super.templateVars,
        'gift': giftName,
        'giftId': '$giftId',
        'count': '$repeatCount',
        'coins': '$totalCoins',
        'amount': amountText ?? '$totalCoins coins',
        if (message != null) 'comment': message!,
      };
}

class LikeEvent extends LiveEvent {
  LikeEvent({
    required super.platform,
    required this.sender,
    required this.count,
    required this.totalLikes,
  });
  final LiveUser sender;
  final int count;
  final int totalLikes;

  @override
  LiveEventType get type => LiveEventType.like;
  @override
  LiveUser get user => sender;
  @override
  String get summary => '${sender.displayName} liked x$count';
  @override
  Map<String, String> get templateVars => {
        ...super.templateVars,
        'count': '$count',
        'totalLikes': '$totalLikes',
      };
}

class FollowEvent extends LiveEvent {
  FollowEvent({required super.platform, required this.sender});
  final LiveUser sender;
  @override
  LiveEventType get type => LiveEventType.follow;
  @override
  LiveUser get user => sender;
  @override
  String get summary => '${sender.displayName} followed';
}

class ShareEvent extends LiveEvent {
  ShareEvent({required super.platform, required this.sender});
  final LiveUser sender;
  @override
  LiveEventType get type => LiveEventType.share;
  @override
  LiveUser get user => sender;
  @override
  String get summary => '${sender.displayName} shared the stream';
}

class JoinEvent extends LiveEvent {
  JoinEvent({required super.platform, required this.sender});
  final LiveUser sender;
  @override
  LiveEventType get type => LiveEventType.join;
  @override
  LiveUser get user => sender;
  @override
  String get summary => '${sender.displayName} joined';
}

class SubscribeEvent extends LiveEvent {
  SubscribeEvent({required super.platform, required this.sender, this.months = 1, this.label});
  final LiveUser sender;
  final int months;

  /// e.g. "became a member", "resubscribed · 6 months".
  final String? label;
  @override
  LiveEventType get type => LiveEventType.subscribe;
  @override
  LiveUser get user => sender;
  @override
  String get summary => '${sender.displayName} ${label ?? 'subscribed${months > 1 ? ' ($months months)' : ''}'}';
  @override
  Map<String, String> get templateVars =>
      {...super.templateVars, 'months': '$months'};
}

class ViewerCountEvent extends LiveEvent {
  ViewerCountEvent({required super.platform, required this.viewers});
  final int viewers;
  @override
  LiveEventType get type => LiveEventType.viewerCount;
  @override
  String get summary => '$viewers viewers';
  @override
  Map<String, String> get templateVars =>
      {...super.templateVars, 'viewers': '$viewers'};
}

/// Raid (Twitch) / host (Kick): another streamer sent their viewers over.
class RaidEvent extends LiveEvent {
  RaidEvent({required super.platform, required this.sender, required this.viewers});
  final LiveUser sender;
  final int viewers;
  @override
  LiveEventType get type => LiveEventType.raid;
  @override
  LiveUser get user => sender;
  @override
  String get summary => '${sender.displayName} raided with $viewers viewers';
  @override
  Map<String, String> get templateVars => {...super.templateVars, 'viewers': '$viewers', 'count': '$viewers'};
}

/// A message was deleted by a moderator on the platform.
class MessageDeletedEvent extends LiveEvent {
  MessageDeletedEvent({required super.platform, required this.messageId});
  final String messageId;
  @override
  LiveEventType get type => LiveEventType.raw;
  @override
  String get summary => 'message removed';
}

class RoomInfoEvent extends LiveEvent {
  RoomInfoEvent({required super.platform, this.roomId, this.title, this.data = const {}});
  final String? roomId;
  final String? title;
  final Map<String, dynamic> data;
  @override
  LiveEventType get type => LiveEventType.roomInfo;
  @override
  String get summary => 'Connected to room ${roomId ?? '?'}${title != null ? ' – $title' : ''}';
}

class StreamEndEvent extends LiveEvent {
  StreamEndEvent({required super.platform, this.reason});
  final String? reason;
  @override
  LiveEventType get type => LiveEventType.streamEnd;
  @override
  String get summary => 'Stream ended${reason != null ? ' ($reason)' : ''}';
}

/// An event the decoder recognised by name but does not model yet.
/// Kept so new TikTok message types are visible in the debug feed.
class RawEvent extends LiveEvent {
  RawEvent({required super.platform, required this.name});
  final String name;
  @override
  LiveEventType get type => LiveEventType.raw;
  @override
  String get summary => name;
}
