import 'dart:math';

import '../core/live_event.dart';

/// What makes an action fire (Tikfinity "events" / Streamer.bot "triggers").
enum TriggerType {
  anyGift,
  specificGift, // gift name == text
  giftMinCoins, // total coins >= number
  follow,
  share,
  join,
  subscribe,
  likeMilestone, // every `number` total likes
  chatCommand, // message starts with !text
  chatKeyword, // message contains text
  anyChat,
  viewerMilestone, // viewer count reaches number
  timer, // every `number` minutes while live
  raid, // Twitch raid / Kick host
  hotkey, // keyboard shortcut (text), works while gaming
  midi, // MIDI note / pad (number)
  streamDeck, // run from Stream Deck / Touch Portal / a link (by name)
  tip, // StreamElements / Streamlabs donation of at least `number`
}

extension TriggerTypeInfo on TriggerType {
  /// Phone (Mobile mode) has no keyboard shortcuts, MIDI, Stream Deck or tip services.
  bool get onMobile => switch (this) {
        TriggerType.hotkey || TriggerType.midi || TriggerType.streamDeck || TriggerType.tip => false,
        _ => true,
      };

  String get label => switch (this) {
        TriggerType.anyGift => 'Any gift',
        TriggerType.specificGift => 'Specific gift',
        TriggerType.giftMinCoins => 'Gift worth N+ coins',
        TriggerType.follow => 'New follower',
        TriggerType.share => 'Stream shared',
        TriggerType.join => 'Viewer joined',
        TriggerType.subscribe => 'Subscriber',
        TriggerType.likeMilestone => 'Every N likes',
        TriggerType.chatCommand => 'Chat command (!cmd)',
        TriggerType.chatKeyword => 'Chat contains word',
        TriggerType.anyChat => 'Any chat message',
        TriggerType.viewerMilestone => 'Viewers reach N',
        TriggerType.timer => 'Timer (every N minutes)',
        TriggerType.raid => 'Raid / host',
        TriggerType.hotkey => 'Hotkey',
        TriggerType.midi => 'MIDI pad / key',
        TriggerType.streamDeck => 'Stream Deck / button',
        TriggerType.tip => 'Tip / donation',
      };

  String get emoji => switch (this) {
        TriggerType.anyGift || TriggerType.specificGift || TriggerType.giftMinCoins => '🎁',
        TriggerType.follow => '➕',
        TriggerType.share => '🔁',
        TriggerType.join => '👋',
        TriggerType.subscribe => '⭐',
        TriggerType.likeMilestone => '❤️',
        TriggerType.chatCommand || TriggerType.chatKeyword || TriggerType.anyChat => '💬',
        TriggerType.viewerMilestone => '👀',
        TriggerType.timer => '⏱️',
        TriggerType.raid => '🚀',
        TriggerType.hotkey => '⌨️',
        TriggerType.midi => '🎹',
        TriggerType.streamDeck => '🎛️',
        TriggerType.tip => '💵',
      };

  bool get needsText =>
      this == TriggerType.chatCommand ||
      this == TriggerType.chatKeyword ||
      this == TriggerType.specificGift ||
      this == TriggerType.hotkey;
  bool get needsNumber =>
      this == TriggerType.giftMinCoins ||
      this == TriggerType.likeMilestone ||
      this == TriggerType.viewerMilestone ||
      this == TriggerType.timer ||
      this == TriggerType.midi ||
      this == TriggerType.tip;

  /// Fired by the streamer, not by stream events.
  bool get isManual => this == TriggerType.hotkey || this == TriggerType.midi || this == TriggerType.streamDeck;
}

class Trigger {
  const Trigger({required this.type, this.text = '', this.number = 0, this.maxNumber = 0, this.platforms = const {}});
  final TriggerType type;
  final String text;
  final int number;

  /// Upper limit for "Gift worth N+ coins" (0 = no limit), so small, big and
  /// huge gifts can each get their own sound.
  final int maxNumber;

  /// Empty = all platforms.
  final Set<PlatformId> platforms;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'text': text,
        'number': number,
        'maxNumber': maxNumber,
        'platforms': platforms.map((p) => p.name).toList(),
      };

  factory Trigger.fromJson(Map<String, dynamic> j) => Trigger(
        type: TriggerType.values.asNameMap()[j['type']] ?? TriggerType.follow,
        text: j['text'] as String? ?? '',
        number: (j['number'] as num?)?.toInt() ?? 0,
        maxNumber: (j['maxNumber'] as num?)?.toInt() ?? 0,
        platforms: {
          for (final p in (j['platforms'] as List? ?? const []))
            if (PlatformId.values.asNameMap()[p] != null) PlatformId.values.asNameMap()[p]!,
        },
      );

  /// Command words for a chat command ("lionking, lk" → [lionking, lk]).
  List<String> get commands => [
        for (final w in text.split(RegExp(r'[,\s]+')))
          if (w.replaceFirst(RegExp(r'^!'), '').trim().isNotEmpty) w.replaceFirst(RegExp(r'^!'), '').trim().toLowerCase(),
      ];

  Trigger copyWith({TriggerType? type, String? text, int? number, int? maxNumber, Set<PlatformId>? platforms}) => Trigger(
        type: type ?? this.type,
        text: text ?? this.text,
        number: number ?? this.number,
        maxNumber: maxNumber ?? this.maxNumber,
        platforms: platforms ?? this.platforms,
      );

  String describe() {
    if (type == TriggerType.chatCommand) return 'Chat command ${commands.map((c) => '!$c').join(' / ')}';
    if (type == TriggerType.chatKeyword) return 'Chat contains "$text"';
    if (type == TriggerType.specificGift) return 'Gift: $text';
    if (type == TriggerType.giftMinCoins) {
      return maxNumber > 0 ? 'Gift worth $number-$maxNumber coins' : 'Gift worth $number+ coins';
    }
    if (type == TriggerType.likeMilestone) return 'Every $number likes';
    if (type == TriggerType.viewerMilestone) return '$number viewers';
    if (type == TriggerType.timer) return 'Every $number min';
    if (type == TriggerType.hotkey) return 'Hotkey ${text.toUpperCase()}';
    if (type == TriggerType.midi) return 'MIDI note $number';
    if (type == TriggerType.tip) return number > 0 ? 'Tip of $number+' : 'Any tip';
    return type.label;
  }
}

enum ActionType {
  speak,
  playSound,
  overlayAlert,
  mediaAlert,
  showAlert,
  addPoints,
  counter,
  webhook,
  log,
  wait,
  obsScene,
  obsSource,
  sendChat,
  spinWheel,
  setVariable,
  goalAdd,
  subathonAdd,
  runAction,
  vtubeHotkey,
  poll,
  streamTitle,
  // 0.10: Streamer.bot-level steps
  ifElse,
  randomPick,
  repeat,
  stop,
  toggleAction,
  obsText,
  obsFilter,
  obsMute,
  obsOutput,
  moderate,
  pressKeys,
  openUrl,
  writeFile,
}

/// Groups shown in the step palette, in plain words.
enum StepGroup { soundVoice, onScreen, obs, chatViewers, logic, counters, pcApps }

extension StepGroupInfo on StepGroup {
  /// Groups shown in Mobile mode (no overlays, OBS or PC apps on a phone).
  bool get onMobile => this != StepGroup.onScreen && this != StepGroup.obs && this != StepGroup.pcApps;

  String get label => switch (this) {
        StepGroup.soundVoice => 'Sound & voice',
        StepGroup.onScreen => 'On screen',
        StepGroup.obs => 'OBS',
        StepGroup.chatViewers => 'Chat & viewers',
        StepGroup.logic => 'Timing & logic',
        StepGroup.counters => 'Counters & goals',
        StepGroup.pcApps => 'PC & apps',
      };
  String get emoji => switch (this) {
        StepGroup.soundVoice => '🔊',
        StepGroup.onScreen => '📺',
        StepGroup.obs => '🎥',
        StepGroup.chatViewers => '💬',
        StepGroup.logic => '🧠',
        StepGroup.counters => '🔢',
        StepGroup.pcApps => '🖥️',
      };
}

extension ActionTypeInfo on ActionType {
  /// Steps that do something useful in Mobile mode.
  bool get onMobile => switch (this) {
        ActionType.webhook || ActionType.log => true,
        _ => group.onMobile,
      };

  String get label => switch (this) {
        ActionType.speak => 'Read out loud (TTS)',
        ActionType.playSound => 'Play sound',
        ActionType.overlayAlert => 'Overlay alert (OBS / LIVE Studio)',
        ActionType.showAlert => 'Pop-up in Leafious',
        ActionType.addPoints => 'Give viewer points',
        ActionType.counter => 'Add to counter',
        ActionType.webhook => 'Call webhook',
        ActionType.log => 'Activity log',
        ActionType.mediaAlert => 'Video / GIF / picture on stream',
        ActionType.wait => 'Wait',
        ActionType.obsScene => 'OBS: switch scene',
        ActionType.obsSource => 'OBS: show / hide a source',
        ActionType.sendChat => 'Send a chat message',
        ActionType.spinWheel => 'Spin a wheel',
        ActionType.setVariable => 'Set a variable',
        ActionType.goalAdd => 'Add to a goal',
        ActionType.subathonAdd => 'Add time to subathon timer',
        ActionType.runAction => 'Run another action',
        ActionType.vtubeHotkey => 'VTube Studio hotkey',
        ActionType.poll => 'Start a Twitch poll',
        ActionType.streamTitle => 'Change stream title',
        ActionType.ifElse => 'If / Otherwise',
        ActionType.randomPick => 'Pick one at random',
        ActionType.repeat => 'Repeat',
        ActionType.stop => 'Stop here',
        ActionType.toggleAction => 'Turn an action on / off',
        ActionType.obsText => 'OBS: change text',
        ActionType.obsFilter => 'OBS: filter on / off',
        ActionType.obsMute => 'OBS: mute / unmute',
        ActionType.obsOutput => 'OBS: record / stream / replay',
        ActionType.moderate => 'Timeout / ban / delete',
        ActionType.pressKeys => 'Press keys',
        ActionType.openUrl => 'Open a website or program',
        ActionType.writeFile => 'Write to a text file',
      };

  StepGroup get group => switch (this) {
        ActionType.speak || ActionType.playSound => StepGroup.soundVoice,
        ActionType.overlayAlert || ActionType.mediaAlert || ActionType.showAlert || ActionType.spinWheel => StepGroup.onScreen,
        ActionType.obsScene || ActionType.obsSource || ActionType.obsText || ActionType.obsFilter || ActionType.obsMute || ActionType.obsOutput =>
          StepGroup.obs,
        ActionType.sendChat || ActionType.addPoints || ActionType.moderate || ActionType.poll || ActionType.streamTitle => StepGroup.chatViewers,
        ActionType.wait ||
        ActionType.ifElse ||
        ActionType.randomPick ||
        ActionType.repeat ||
        ActionType.stop ||
        ActionType.runAction ||
        ActionType.toggleAction =>
          StepGroup.logic,
        ActionType.counter || ActionType.setVariable || ActionType.goalAdd || ActionType.subathonAdd => StepGroup.counters,
        ActionType.pressKeys || ActionType.openUrl || ActionType.writeFile || ActionType.webhook || ActionType.vtubeHotkey || ActionType.log =>
          StepGroup.pcApps,
      };

  /// Steps that hold other steps inside them.
  bool get hasChildren => this == ActionType.ifElse || this == ActionType.randomPick || this == ActionType.repeat;

  String get emoji => switch (this) {
        ActionType.speak => '🗣️',
        ActionType.playSound => '🔊',
        ActionType.overlayAlert => '📺',
        ActionType.showAlert => '🔔',
        ActionType.addPoints => '🍀',
        ActionType.counter => '🔢',
        ActionType.webhook => '🌐',
        ActionType.log => '📝',
        ActionType.mediaAlert => '🎬',
        ActionType.wait => '⏳',
        ActionType.obsScene => '🎥',
        ActionType.obsSource => '👁️',
        ActionType.sendChat => '💬',
        ActionType.spinWheel => '🎡',
        ActionType.setVariable => '🧮',
        ActionType.goalAdd => '🎯',
        ActionType.subathonAdd => '⏱️',
        ActionType.runAction => '🔗',
        ActionType.vtubeHotkey => '🧸',
        ActionType.poll => '📊',
        ActionType.streamTitle => '🏷️',
        ActionType.ifElse => '🔀',
        ActionType.randomPick => '🎲',
        ActionType.repeat => '🔁',
        ActionType.stop => '🛑',
        ActionType.toggleAction => '🎚️',
        ActionType.obsText => '🔤',
        ActionType.obsFilter => '🪄',
        ActionType.obsMute => '🔇',
        ActionType.obsOutput => '⏺️',
        ActionType.moderate => '🛡️',
        ActionType.pressKeys => '⌨️',
        ActionType.openUrl => '🌍',
        ActionType.writeFile => '📄',
      };

  bool get usesText => const {
        ActionType.speak,
        ActionType.overlayAlert,
        ActionType.mediaAlert,
        ActionType.showAlert,
        ActionType.webhook,
        ActionType.log,
        ActionType.sendChat,
        ActionType.setVariable,
        ActionType.poll,
        ActionType.streamTitle,
        ActionType.obsText,
        ActionType.pressKeys,
        ActionType.writeFile,
        ActionType.openUrl,
      }.contains(this);
}

/// One step a rule runs. `text` is a template: {user} {nickname} {comment}
/// {args} {gift} {coins} {count} {points} {viewers} {milestone}.
/// `target` = sound id, webhook URL or counter name. `amount` = points/counter.
///
/// If / Otherwise: `text` = left value (e.g. {coins}), `extra` = operator
/// (>= > == != < <= contains), `target` = right value; `steps` run when true,
/// `elseSteps` when false. Pick one at random / Repeat: `steps`.
class RuleAction {
  const RuleAction({
    required this.type,
    this.text = '',
    this.target = '',
    this.amount = 1,
    this.extra = '',
    this.steps = const [],
    this.elseSteps = const [],
  });
  final ActionType type;
  final String text;
  final String target;
  final int amount;

  /// Second setting for some steps: OBS scene of a source, media screen 1-8,
  /// chat platform, alert sound, If operator.
  final String extra;

  final List<RuleAction> steps;
  final List<RuleAction> elseSteps;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'text': text,
        'target': target,
        'amount': amount,
        if (extra.isNotEmpty) 'extra': extra,
        if (steps.isNotEmpty) 'steps': steps.map((a) => a.toJson()).toList(),
        if (elseSteps.isNotEmpty) 'else': elseSteps.map((a) => a.toJson()).toList(),
      };

  factory RuleAction.fromJson(Map<String, dynamic> j) => RuleAction(
        type: ActionType.values.asNameMap()[j['type']] ?? ActionType.log,
        text: j['text'] as String? ?? '',
        target: j['target'] as String? ?? '',
        amount: (j['amount'] as num?)?.toInt() ?? 1,
        extra: j['extra'] as String? ?? '',
        steps: [for (final a in (j['steps'] as List? ?? const [])) RuleAction.fromJson(a as Map<String, dynamic>)],
        elseSteps: [for (final a in (j['else'] as List? ?? const [])) RuleAction.fromJson(a as Map<String, dynamic>)],
      );
}

/// Who may set off an action (chat commands, gifts…). The streamer always can.
enum Audience { everyone, followers, subscribers, moderators }

extension AudienceInfo on Audience {
  String get label => switch (this) {
        Audience.everyone => 'Everyone',
        Audience.followers => 'Followers',
        Audience.subscribers => 'Subs / members',
        Audience.moderators => 'Mods only',
      };
  bool allows(LiveUser? u) {
    if (this == Audience.everyone || u == null || u.isOwner) return true;
    return switch (this) {
      Audience.followers => u.isFollower || u.isSubscriber || u.isModerator,
      Audience.subscribers => u.isSubscriber || u.isModerator,
      Audience.moderators => u.isModerator,
      Audience.everyone => true,
    };
  }
}

class Rule {
  Rule({
    String? id,
    required this.name,
    Trigger? trigger,
    List<Trigger>? triggers,
    required this.actions,
    this.enabled = true,
    int cooldownSeconds = 0,
    bool perUserCooldown = false,
    int? userCooldownSeconds,
    this.audience = Audience.everyone,
  })  : id = id ?? newId(),
        triggers = triggers ?? [if (trigger != null) trigger],
        // Older saves had one cooldown that was either global or per viewer.
        cooldownSeconds = userCooldownSeconds == null && perUserCooldown ? 0 : cooldownSeconds,
        userCooldownSeconds = userCooldownSeconds ?? (perUserCooldown ? cooldownSeconds : 0);

  final String id;
  String name;

  /// Any of these sets the action off ("!lionking" OR a Lion gift…).
  List<Trigger> triggers;
  List<RuleAction> actions;
  bool enabled;

  /// Seconds before anyone can set it off again.
  int cooldownSeconds;

  /// Seconds before the same viewer can set it off again.
  int userCooldownSeconds;
  Audience audience;

  /// The first trigger (older code and the action list show this one).
  Trigger get trigger => triggers.isEmpty ? const Trigger(type: TriggerType.streamDeck) : triggers.first;
  set trigger(Trigger t) {
    if (triggers.isEmpty) {
      triggers = [t];
    } else {
      triggers[0] = t;
    }
  }
  bool get perUserCooldown => userCooldownSeconds > 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'enabled': enabled,
        'cooldownSeconds': cooldownSeconds,
        'userCooldownSeconds': userCooldownSeconds,
        'audience': audience.name,
        'trigger': trigger.toJson(), // kept so older versions can still read it
        'triggers': triggers.map((t) => t.toJson()).toList(),
        'actions': actions.map((a) => a.toJson()).toList(),
      };

  factory Rule.fromJson(Map<String, dynamic> j) => Rule(
        id: j['id'] as String?,
        name: j['name'] as String? ?? 'Action',
        enabled: j['enabled'] as bool? ?? true,
        cooldownSeconds: (j['cooldownSeconds'] as num?)?.toInt() ?? 0,
        perUserCooldown: j['perUserCooldown'] as bool? ?? false,
        userCooldownSeconds: (j['userCooldownSeconds'] as num?)?.toInt(),
        audience: Audience.values.asNameMap()[j['audience']] ?? Audience.everyone,
        triggers: j['triggers'] is List
            ? [for (final t in j['triggers'] as List) Trigger.fromJson(t as Map<String, dynamic>)]
            : [if (j['trigger'] is Map) Trigger.fromJson(j['trigger'] as Map<String, dynamic>)],
        actions: [
          for (final a in (j['actions'] as List? ?? const [])) RuleAction.fromJson(a as Map<String, dynamic>),
        ],
      );

  Rule copy() => Rule.fromJson(toJson()..remove('id'));

  static String newId() {
    final r = Random();
    return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${r.nextInt(1 << 30).toRadixString(36)}';
  }

  /// Ready-made actions shown in the "Quick add" gallery and on first launch.
  /// Gifts are tiered so a Rose and a Universe never sound the same.
  static List<Rule> templates() => [
        Rule(
          name: 'Small gift thanks',
          trigger: const Trigger(type: TriggerType.giftMinCoins, number: 1, maxNumber: 99),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'coins'),
            RuleAction(type: ActionType.speak, text: '{nickname}, thank you for the {gift}!'),
          ],
        ),
        Rule(
          name: 'Big gift celebration',
          trigger: const Trigger(type: TriggerType.giftMinCoins, number: 100, maxNumber: 999),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'chaching'),
            RuleAction(type: ActionType.overlayAlert, text: '🎉 {nickname} sent {gift}! ({amount})'),
            RuleAction(type: ActionType.speak, text: 'Wow, {nickname}! Thank you so much for the {gift}!'),
          ],
        ),
        Rule(
          name: 'HUGE gift hype',
          trigger: const Trigger(type: TriggerType.giftMinCoins, number: 1000),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'epic'),
            RuleAction(type: ActionType.overlayAlert, text: '🚨 {nickname} just sent {gift}!! ({amount}) 🚨'),
            RuleAction(type: ActionType.speak, text: 'No way! {nickname} just sent {gift}! Everybody say thank you!'),
          ],
        ),
        Rule(
          name: 'Follower shout-out',
          trigger: const Trigger(type: TriggerType.follow),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'sparkle'),
            RuleAction(type: ActionType.overlayAlert, text: '{nickname} just followed! 🍀'),
            RuleAction(type: ActionType.speak, text: 'Thanks for the follow, {nickname}!'),
          ],
          cooldownSeconds: 3,
        ),
        Rule(
          name: 'Like milestone',
          trigger: const Trigger(type: TriggerType.likeMilestone, number: 1000),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'levelup'),
            RuleAction(type: ActionType.overlayAlert, text: '❤️ {milestone} likes! Keep tapping!'),
          ],
        ),
        Rule(
          name: 'Raid welcome',
          trigger: const Trigger(type: TriggerType.raid),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'airhorn'),
            RuleAction(type: ActionType.overlayAlert, text: '🚀 {nickname} is raiding with {viewers} viewers!'),
            RuleAction(type: ActionType.speak, text: 'Raid incoming! Welcome {nickname} and everyone!'),
          ],
        ),
        Rule(
          name: 'New subscriber',
          trigger: const Trigger(type: TriggerType.subscribe),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'fanfare'),
            RuleAction(type: ActionType.overlayAlert, text: '⭐ {nickname} subscribed!'),
          ],
        ),
        Rule(
          name: 'Share thanks',
          enabled: false,
          trigger: const Trigger(type: TriggerType.share),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'whoosh'),
            RuleAction(type: ActionType.speak, text: '{nickname} shared the stream!'),
          ],
          cooldownSeconds: 10,
        ),
        Rule(
          name: '!points command',
          trigger: const Trigger(type: TriggerType.chatCommand, text: 'points'),
          actions: const [RuleAction(type: ActionType.speak, text: '{nickname} has {points} points')],
          cooldownSeconds: 20,
          perUserCooldown: true,
        ),
        Rule(
          name: 'Welcome new viewers',
          enabled: false,
          trigger: const Trigger(type: TriggerType.join),
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'dingdong'),
            RuleAction(type: ActionType.speak, text: 'Welcome {nickname}!'),
          ],
          cooldownSeconds: 15,
        ),
        Rule(
          name: 'Lion King (!lionking)',
          triggers: const [
            Trigger(type: TriggerType.chatCommand, text: 'lionking, lk'),
            Trigger(type: TriggerType.specificGift, text: 'Lion'),
          ],
          actions: const [
            RuleAction(type: ActionType.playSound, target: 'fanfare'),
            RuleAction(type: ActionType.overlayAlert, text: '🦁 {nickname} is the Lion King!', amount: 5),
            RuleAction(type: ActionType.counter, target: 'lions', amount: 1),
            RuleAction(type: ActionType.ifElse, text: '{isMod}', extra: '==', target: 'true', steps: [
              RuleAction(type: ActionType.speak, text: 'All hail mod {nickname}, the Lion King!'),
            ], elseSteps: [
              RuleAction(type: ActionType.speak, text: '{nickname} roars! That makes {counter:lions} lions today.'),
            ]),
          ],
          cooldownSeconds: 10,
          userCooldownSeconds: 30,
        ),
        Rule(
          name: 'Follow reminder',
          enabled: false,
          trigger: const Trigger(type: TriggerType.timer, number: 10),
          actions: const [
            RuleAction(type: ActionType.overlayAlert, text: 'Enjoying the stream? Tap follow! 🍀'),
            RuleAction(type: ActionType.playSound, target: 'powerup'),
          ],
        ),
      ];

  /// Upgrades actions saved by older versions to the new tiered gift sounds.
  /// Returns null when nothing needed changing.
  static List<Rule>? upgradeSaved(List<Rule> saved) {
    const renamed = {'Gift thank-you': 'Small gift thanks'};
    final byName = {for (final t in templates()) t.name: t};
    var changed = false;
    final out = <Rule>[];
    for (final r in saved) {
      final t = byName[renamed[r.name] ?? r.name];
      if (t == null) {
        out.add(r);
        continue;
      }
      changed = true;
      out.add(Rule(
        id: r.id,
        name: t.name,
        enabled: r.enabled,
        triggers: [t.trigger],
        actions: t.actions,
        cooldownSeconds: t.cooldownSeconds,
        userCooldownSeconds: t.userCooldownSeconds,
      ));
    }
    for (final t in templates()) {
      if (!out.any((r) => r.name == t.name) && (t.trigger.type == TriggerType.giftMinCoins || t.trigger.type == TriggerType.raid || t.trigger.type == TriggerType.subscribe)) {
        out.add(t);
        changed = true;
      }
    }
    return changed ? out : null;
  }
}
