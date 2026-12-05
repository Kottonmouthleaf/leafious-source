import 'dart:async';

import 'package:vibration/vibration.dart';

import '../core/app_log.dart';
import '../core/live_event.dart';
import '../features/community.dart';
import '../state/app_state.dart';
import 'mobile_prefs.dart';
import 'mobile_session.dart';

/// Everything Mobile mode adds on top of the shared Leafious engine:
/// one-platform live, background running + lock-screen card, the smart voice
/// line, earbuds-only, spoken subathon / goal callouts, check-ins, welcome
/// callouts, coach reminders and vibration. Only created on Android / iPhone.
class MobileController {
  MobileController(this.state) : prefs = MobilePrefs(state.store) {
    session = MobileSession(onButton: _onLockButton, onHeadphones: (_) => state.refreshUi());
  }

  final AppState state;
  final MobilePrefs prefs;
  late final MobileSession session;

  Timer? _poll;
  DateTime _lastCard = DateTime.fromMillisecondsSinceEpoch(0);
  bool _wasActive = false;

  bool get headphones => session.headphones;

  Future<void> start() async {
    await session.init();
    state.addListener(_onState);
    if (prefs.autoConnect) {
      Future<void>.delayed(const Duration(seconds: 2), () async {
        if (!state.anyActive && state.channelReady(prefs.platform)) await goLive();
      });
    }
  }

  // ------------------------------------------------------------ go live
  Future<void> goLive() async {
    final id = prefs.platform;
    final ch = state.store.channelFor(id.name);
    if (ch.isEmpty) return;
    await state.connect(id, ch);
  }

  Future<void> endLive() async {
    for (final id in state.connectedPlatforms.toList()) {
      await state.disconnect(id);
    }
    for (final id in PlatformId.values) {
      if (state.statusOf(id).isActive) await state.disconnect(id);
    }
  }

  void _onState() {
    final active = state.anyActive;
    if (active && !_wasActive) {
      _wasActive = true;
      _resetSessionMarks();
      unawaited(session.start(title: _cardTitle(), text: _cardText(), voicePaused: prefs.voicePaused));
      _poll ??= Timer.periodic(const Duration(seconds: 5), (_) => _tick());
    } else if (!active && _wasActive) {
      _wasActive = false;
      _poll?.cancel();
      _poll = null;
      unawaited(session.stop());
    }
  }

  // --------------------------------------------------------- lock screen
  String _cardTitle() {
    final live = state.connectedPlatforms;
    if (live.isEmpty) return 'Leafious · connecting to ${prefs.platform.label}…';
    return 'Leafious · LIVE on ${live.first.label}${prefs.voicePaused ? ' · voice paused' : ''}';
  }

  String _cardText() {
    final s = state.stats;
    final parts = <String>['👀 ${s.viewers}', '❤️ ${compact(s.totalLikes)}', '🪙 ${compact(s.coins)}', '➕ ${s.follows}'];
    if (state.subathon.running) parts.add('⏳ ${_clock(state.subathon.left)}');
    final g = _nextGoal();
    if (g != null) {
      final pct = (state.goalCurrent(g) * 100 / (g.target <= 0 ? 1 : g.target)).clamp(0, 100).round();
      parts.add('🎯 ${g.title} $pct%');
    }
    return parts.join('  ·  ');
  }

  Goal? _nextGoal() {
    Goal? best;
    var bestPct = -1.0;
    for (final g in state.goals) {
      if (g.target <= 0) continue;
      final p = state.goalCurrent(g) / g.target;
      if (p < 1 && p > bestPct) {
        bestPct = p;
        best = g;
      }
    }
    return best;
  }

  void _onLockButton(String id) {
    AppLog.i('mobile: lock-screen $id');
    switch (id) {
      case LockButton.voice:
        setVoicePaused(!prefs.voicePaused);
      case LockButton.skip:
        state.tts.clearQueue();
        unawaited(state.tts.stop());
      case LockButton.end:
        unawaited(endLive());
    }
  }

  void setVoicePaused(bool v) {
    prefs.voicePaused = v;
    if (v) unawaited(state.tts.stop());
    unawaited(session.update(title: _cardTitle(), text: _cardText(), voicePaused: v));
    state.refreshUi();
  }

  // ------------------------------------------------------------- voice
  static final _emoji = RegExp(
    r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{1F1E6}-\u{1F1FF}\u{FE0F}\u{200D}\u{20E3}]',
    unicode: true,
  );
  static final _stretch = RegExp(r'(.)\1{3,}');
  final Map<String, DateTime> _recent = {};

  /// True when Leafious is allowed to make sound right now.
  bool canTalk({bool coach = false}) {
    if (prefs.voicePaused) return false;
    if ((prefs.earbudsOnly || (coach && prefs.coachEarbudsOnly)) && !session.headphones) return false;
    return true;
  }

  /// Every spoken line on a phone goes through here.
  /// priority: 0 = chat / normal, 1 = follows & subs, 2 = big gifts, goals, subathon.
  void say(String text, {int priority = 0, bool coach = false}) {
    if (!canTalk(coach: coach)) return;
    var t = text;
    if (prefs.smartVoice) {
      t = t.replaceAll(_emoji, '').replaceAllMapped(_stretch, (m) => '${m[1]}${m[1]}').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
      if (t.isEmpty || RegExp(r'^[\W_]+$').hasMatch(t)) return;
      final key = t.toLowerCase();
      final now = DateTime.now();
      final seen = _recent[key];
      if (priority == 0 && seen != null && now.difference(seen).inSeconds < 30) return; // repeated spam
      _recent[key] = now;
      if (_recent.length > 200) _recent.remove(_recent.keys.first);
      if (priority == 0 && state.tts.queued >= 3) return; // falling behind: skip chat, keep alerts
    }
    if (priority >= 2 && prefs.smartVoice) {
      state.tts.sayFirst(t);
    } else {
      state.tts.say(t);
    }
  }

  /// Chat read-outs are skipped in battery saver.
  bool get readChat => !prefs.batterySaver;

  int priorityOf(LiveEvent? e) => switch (e) {
        final GiftEvent g when g.totalCoins >= prefs.bigGift => 2,
        GiftEvent() || FollowEvent() || SubscribeEvent() || RaidEvent() => 1,
        _ => 0,
      };

  Future<void> buzz({bool strong = false}) async {
    if (!prefs.vibrate) return;
    try {
      if (await Vibration.hasVibrator() == true) {
        await Vibration.vibrate(pattern: strong ? [0, 250, 120, 250] : [0, 180]);
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------- events
  final Set<String> _welcomed = {};

  void onEvent(LiveEvent e) {
    switch (e) {
      case final GiftEvent g when g.isFinal && g.totalCoins >= prefs.bigGift:
        unawaited(buzz(strong: true));
      case final ChatEvent c when prefs.welcome:
        final key = '${c.platform.name}:${c.sender.id}';
        if (c.sender.isOwner || c.sender.displayName.trim().isEmpty || c.sender.username.isEmpty) return;
        if (state.stats.firstTimers.contains(key) && _welcomed.add(key)) {
          say('Welcome in, ${c.sender.displayName}!', priority: 1);
        }
      default:
        break;
    }
  }

  // ---------------------------------------------------------- callouts
  final Set<String> _goalMarks = {};
  Duration? _lastLeft;
  bool _subathonEnded = false;
  DateTime _lastCheckIn = DateTime.now();
  DateTime _lastCoach = DateTime.now();
  DateTime _lastWater = DateTime.now();
  int _coachFollows = 0, _coachShares = 0, _coachLikes = 0, _coachTurn = 0;
  SessionStats? _statsRef;

  void _resetSessionMarks() {
    _goalMarks.clear();
    _welcomed.clear();
    _lastLeft = null;
    _subathonEnded = false;
    _lastCheckIn = _lastCoach = _lastWater = DateTime.now();
    _coachFollows = _coachShares = _coachLikes = 0;
    _statsRef = state.stats;
    // goals already past a mark when going live are not announced again
    for (final g in state.goals) {
      for (final m in const [50, 90, 100]) {
        if (g.target > 0 && state.goalCurrent(g) * 100 >= g.target * m) _goalMarks.add('${g.id}:$m');
      }
    }
  }

  void _tick() {
    if (!identical(_statsRef, state.stats)) _resetSessionMarks();
    final now = DateTime.now();
    if (prefs.callouts) {
      _subathonCallouts();
      _goalCallouts();
    }
    final every = prefs.checkInMinutes;
    if (every > 0 && state.isLive && now.difference(_lastCheckIn).inMinutes >= every) {
      _lastCheckIn = now;
      _checkIn();
    }
    if (prefs.coach && state.isLive) _coachTick(now);
    final cardEvery = prefs.batterySaver ? 60 : 15;
    if (now.difference(_lastCard).inSeconds >= cardEvery) {
      _lastCard = now;
      unawaited(session.update(title: _cardTitle(), text: _cardText(), voicePaused: prefs.voicePaused));
    }
  }

  void _subathonCallouts() {
    final sa = state.subathon;
    if (!sa.running) {
      _lastLeft = null;
      return;
    }
    final left = sa.left;
    final prev = _lastLeft;
    _lastLeft = left;
    if (prev == null) return;
    // time added since the last check (5 s pass between checks)
    final added = left - (prev - const Duration(seconds: 5));
    if (added.inSeconds >= 60) {
      say('${_spokenDuration(added)} added to the subathon. ${_spokenDuration(left)} left.', priority: 1);
    }
    for (final m in const [60, 30, 10, 5, 1]) {
      final mark = Duration(minutes: m);
      if (prev > mark && left <= mark) {
        say('Subathon: ${m == 1 ? 'one minute' : '$m minutes'} left!', priority: 2);
        unawaited(buzz());
      }
    }
    if (left <= Duration.zero && !_subathonEnded) {
      _subathonEnded = true;
      say('The subathon timer just ran out!', priority: 2);
      unawaited(buzz(strong: true));
    } else if (left > Duration.zero) {
      _subathonEnded = false;
    }
  }

  void _goalCallouts() {
    for (final g in state.goals) {
      if (g.target <= 0) continue;
      final cur = state.goalCurrent(g);
      for (final m in const [100, 90, 50]) {
        if (cur * 100 < g.target * m) continue;
        if (!_goalMarks.add('${g.id}:$m')) break;
        // mark lower ones too so a jump straight to 100% is one callout
        for (final lower in const [50, 90]) {
          if (lower < m) _goalMarks.add('${g.id}:$lower');
        }
        if (m == 100) {
          say('Goal reached! ${g.title}: ${_short(cur)} out of ${_short(g.target)}.', priority: 2);
          unawaited(buzz(strong: true));
        } else if (m == 90) {
          say('Almost there: ${g.title} is at 90 percent. ${_short(g.target - cur)} to go.', priority: 1);
        } else {
          say('${g.title} is halfway there.', priority: 1);
        }
        break;
      }
    }
  }

  void _checkIn() {
    final s = state.stats;
    final mins = DateTime.now().difference(s.liveSince ?? s.started).inMinutes;
    final parts = <String>[
      'Check in: ${_spokenDuration(Duration(minutes: mins))} live.',
      '${s.viewers} watching.',
      '${_short(s.totalLikes)} likes,',
      '${_short(s.coins)} coins,',
      '${s.follows} new followers.',
    ];
    if (state.subathon.running) parts.add('Subathon: ${_spokenDuration(state.subathon.left)} left.');
    say(parts.join(' '), priority: 1, coach: true);
  }

  void _coachTick(DateTime now) {
    final s = state.stats;
    if (now.difference(_lastWater).inMinutes >= 30) {
      _lastWater = now;
      say('Quick reminder: take a sip of water.', coach: true, priority: 1);
      return;
    }
    if (now.difference(_lastCoach).inMinutes < 8) return;
    _lastCoach = now;
    final newFollows = s.follows - _coachFollows;
    final newShares = s.shares - _coachShares;
    final newLikes = s.totalLikes - _coachLikes;
    _coachFollows = s.follows;
    _coachShares = s.shares;
    _coachLikes = s.totalLikes;
    final tips = <String>[
      if (newFollows == 0) 'No new follows in a while. Ask everyone to tap follow so they catch your next live.',
      if (newShares == 0) 'Ask viewers to share the live with a friend. Shares bring new people in.',
      if (newLikes < 200) 'Likes are slow. Ask chat to tap the screen and help hit the like goal.',
      if (s.viewers > 0 && s.chats > 0) 'Say hi to the newest names in chat and ask them a question.',
      'Tell new viewers what this stream is about.',
    ];
    say(tips[_coachTurn++ % tips.length], coach: true, priority: 1);
  }

  // ------------------------------------------------------------ helpers
  static String _short(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)} million';
    if (n >= 10000) return '${(n / 1000).round()} thousand';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)} thousand';
    return '$n';
  }

  static String _clock(Duration d) {
    if (d.isNegative) return '0:00';
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }

  static String _spokenDuration(Duration d) {
    if (d.isNegative) return 'no time';
    final h = d.inHours, m = d.inMinutes % 60;
    if (h > 0 && m > 0) return '$h hour${h == 1 ? '' : 's'} $m minute${m == 1 ? '' : 's'}';
    if (h > 0) return '$h hour${h == 1 ? '' : 's'}';
    if (m > 0) return '$m minute${m == 1 ? '' : 's'}';
    return 'less than a minute';
  }

  /// Short number for cards ("1.2K").
  static String compact(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  static String clock(Duration d) => _clock(d);

  static String spoken(Duration d) => _spokenDuration(d);

  void dispose() {
    _poll?.cancel();
    state.removeListener(_onState);
    session.dispose();
  }
}
