import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../core/live_event.dart';
import 'rule.dart';

class AlertMessage {
  AlertMessage(this.text, {this.ruleName});
  final String text;
  final String? ruleName;
  final DateTime at = DateTime.now();
}

class ActivityEntry {
  ActivityEntry(this.text, {this.isError = false, this.emoji = '⚡'});
  final String text;
  final bool isError;
  final String emoji;
  final DateTime at = DateTime.now();
}

/// Where actions go. Implemented by AppState so the engine stays testable.
abstract class ActionSink {
  void speak(String text);
  void playSound(String soundId);
  void overlayAlert(String text, {LiveEvent? event, String? sound});
  void addPoints(LiveUser user, int amount, PlatformId platform);

  /// Video / GIF / picture from My Media on a "My Actions" overlay screen.
  void mediaAlert(String file, String caption, int seconds, int screen, {LiveEvent? event});

  /// OBS steps. Return null when done, or a short problem description.
  Future<String?> obsScene(String scene);
  Future<String?> obsSource(String source, String scene, int mode);

  /// Sends chat on [platform] ('' = the platform the event came from).
  Future<String?> sendChatTo(String platform, String text, {LiveEvent? event});
  void spinWheel(String wheelId, {LiveEvent? event});
  void goalAdd(String goalId, int amount);
  void subathonAdd(int seconds);
  Future<String?> vtubeHotkey(String hotkey);

  /// "Question | answer 1 | answer 2 …" for [seconds].
  Future<String?> startPoll(String spec, int seconds);
  Future<String?> setStreamTitle(String platform, String title);

  // ---- 0.10 steps (return null when done, or a short problem description)
  /// Alert with your own picture / GIF / video (My Media file name) and sound.
  void overlayAlertWith(String text, {LiveEvent? event, String image = '', String sound = '', int seconds = 5});
  Future<String?> obsText(String source, String text);
  Future<String?> obsFilter(String source, String filter, int mode);
  Future<String?> obsMute(String input, int mode);

  /// what: record / stream / replay / virtualcam; mode: 0 stop, 1 start, 2 toggle (replay: save).
  Future<String?> obsOutput(String what, int mode);

  /// action: timeout / ban / delete. Acts on the viewer of [event].
  Future<String?> moderateViewer(String action, int seconds, LiveEvent? event);
  Future<String?> pressKeys(String combo);
  Future<String?> openUrl(String target);
  Future<String?> writeFile(String file, String text, {bool append = false});

  /// Counters, variables or an action's on/off changed (so they can be saved).
  void engineStateChanged();
}

/// Evaluates rules against incoming events and runs their actions.
/// Platform-agnostic: every future platform gets automations for free.
class AutomationEngine {
  AutomationEngine({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;
  final _alerts = StreamController<AlertMessage>.broadcast();
  final _activity = StreamController<ActivityEntry>.broadcast();

  List<Rule> rules = [];
  final Map<String, int> counters = {};
  ActionSink? sink;

  /// Adds per-event template values such as {points}.
  Map<String, String> Function(LiveEvent event)? enrich;

  final Map<String, DateTime> _lastFired = {};
  final Map<String, DateTime> _timerLast = {};
  int _lastLikeTotal = 0;
  int _lastViewerCount = 0;

  Stream<AlertMessage> get alerts => _alerts.stream;

  /// Shows a pop-up inside Leafious (used when no OBS overlay is open).
  void popUp(String text, {String? ruleName}) => _alerts.add(AlertMessage(text, ruleName: ruleName));
  Stream<ActivityEntry> get activity => _activity.stream;

  void resetSession() {
    _lastFired.clear();
    _timerLast.clear();
    _lastLikeTotal = 0;
    _lastViewerCount = 0;
  }

  void handle(LiveEvent event) {
    for (final rule in rules) {
      if (!rule.enabled) continue;
      Map<String, String>? match;
      for (final t in rule.triggers) {
        if (t.type == TriggerType.timer) continue;
        match = _match(t, event);
        if (match != null) break;
      }
      if (match == null) continue;
      if (!rule.audience.allows(event.user)) continue;
      if (!_passCooldown(rule, event.user?.id)) continue;
      run(rule, event: event, extra: match);
    }
    if (event is LikeEvent && event.totalLikes > 0) _lastLikeTotal = event.totalLikes;
    if (event is ViewerCountEvent) _lastViewerCount = event.viewers;
  }

  /// Call periodically while live; fires timer rules.
  void tick({DateTime? now}) {
    final t = now ?? DateTime.now();
    for (final rule in rules) {
      if (!rule.enabled) continue;
      for (var i = 0; i < rule.triggers.length; i++) {
        final trig = rule.triggers[i];
        if (trig.type != TriggerType.timer || trig.number <= 0) continue;
        final key = '${rule.id}#$i';
        final last = _timerLast[key];
        if (last == null) {
          _timerLast[key] = t; // first interval starts when going live
          continue;
        }
        if (t.difference(last).inSeconds >= trig.number * 60) {
          _timerLast[key] = t;
          run(rule);
        }
      }
    }
  }

  /// Hotkey pressed (normalised like "ctrl+shift+f1").
  void fireHotkey(String combo) {
    for (final rule in rules) {
      if (rule.enabled && rule.triggers.any((t) => t.type == TriggerType.hotkey && normalizeCombo(t.text) == combo)) {
        if (_passCooldown(rule, null)) run(rule);
      }
    }
  }

  /// A StreamElements / Streamlabs tip.
  void fireTip({required String name, required double amount, required String amountText, String message = '', String source = ''}) {
    for (final rule in rules) {
      if (!rule.enabled || !rule.triggers.any((t) => t.type == TriggerType.tip && amount >= t.number)) continue;
      if (!_passCooldown(rule, name)) continue;
      run(rule, extra: {
        'user': name,
        'nickname': name,
        'amount': amountText,
        'coins': amount.toStringAsFixed(2),
        'message': message,
        'comment': message,
        'source': source,
      });
    }
  }

  void fireMidi(int note) {
    for (final rule in rules) {
      if (rule.enabled && rule.triggers.any((t) => t.type == TriggerType.midi && t.number == note)) {
        if (_passCooldown(rule, null)) run(rule);
      }
    }
  }

  /// Runs an action by name or id (Stream Deck, Touch Portal, links). Returns false if not found.
  bool runByName(String name, {Map<String, String> extra = const {}}) {
    final r = findRule(name);
    if (r == null || !r.enabled) return false;
    run(r, extra: extra);
    return true;
  }

  static String normalizeCombo(String raw) {
    final parts = raw.toLowerCase().replaceAll(' ', '').split('+').where((p) => p.isNotEmpty).toList();
    const order = ['ctrl', 'alt', 'shift', 'win'];
    final mods = [for (final m in order) if (parts.contains(m) || (m == 'ctrl' && parts.contains('control'))) m];
    final keys = parts.where((p) => !order.contains(p) && p != 'control').toList();
    return [...mods, ...keys].join('+');
  }

  /// What [t] would hand to the steps for [e], or null when it doesn't match.
  /// Used by the ▶ Test button so tests behave like the real thing.
  Map<String, String>? matchFor(Trigger t, LiveEvent e) => _match(t, e);

  Map<String, String>? _match(Trigger t, LiveEvent e) {
    if (t.platforms.isNotEmpty && !t.platforms.contains(e.platform)) return null;
    switch (t.type) {
      case TriggerType.chatCommand:
        if (e is! ChatEvent || t.text.isEmpty) return null;
        final msg = e.message.trim();
        final lower = msg.toLowerCase();
        for (final word in t.commands) {
          final cmd = '!$word';
          if (lower == cmd || lower.startsWith('$cmd ')) {
            final args = msg.length > cmd.length ? msg.substring(cmd.length).trim() : '';
            final parts = args.isEmpty ? const <String>[] : args.split(RegExp(r'\s+'));
            return {
              'args': args,
              'command': word,
              for (var i = 0; i < parts.length && i < 9; i++) 'arg${i + 1}': parts[i],
              // "!hug @name" → {target} = name
              if (parts.isNotEmpty) 'target': parts.first.replaceFirst(RegExp(r'^@'), ''),
            };
          }
        }
        return null;
      case TriggerType.chatKeyword:
        if (e is! ChatEvent || t.text.isEmpty) return null;
        return e.message.toLowerCase().contains(t.text.toLowerCase()) ? {} : null;
      case TriggerType.anyChat:
        return e is ChatEvent ? {} : null;
      case TriggerType.anyGift:
        return (e is GiftEvent && e.isFinal) ? {} : null;
      case TriggerType.specificGift:
        return (e is GiftEvent && e.isFinal && e.giftName.toLowerCase() == t.text.trim().toLowerCase()) ? {} : null;
      case TriggerType.giftMinCoins:
        return (e is GiftEvent && e.isFinal && e.totalCoins >= t.number && (t.maxNumber <= 0 || e.totalCoins <= t.maxNumber))
            ? {}
            : null;
      case TriggerType.follow:
        return e is FollowEvent ? {} : null;
      case TriggerType.share:
        return e is ShareEvent ? {} : null;
      case TriggerType.join:
        return e is JoinEvent ? {} : null;
      case TriggerType.subscribe:
        return e is SubscribeEvent ? {} : null;
      case TriggerType.likeMilestone:
        if (e is! LikeEvent || t.number <= 0 || e.totalLikes <= 0) return null;
        final before = _lastLikeTotal ~/ t.number;
        final after = e.totalLikes ~/ t.number;
        return after > before ? {'milestone': '${after * t.number}'} : null;
      case TriggerType.viewerMilestone:
        if (e is! ViewerCountEvent || t.number <= 0) return null;
        return (_lastViewerCount < t.number && e.viewers >= t.number) ? {'milestone': '${t.number}'} : null;
      case TriggerType.raid:
        return e is RaidEvent ? {} : null;
      case TriggerType.timer:
      case TriggerType.hotkey:
      case TriggerType.midi:
      case TriggerType.streamDeck:
      case TriggerType.tip:
        return null;
    }
  }

  bool _passCooldown(Rule rule, String? userId) {
    final now = DateTime.now();
    bool cooling(String key, int secs) {
      if (secs <= 0) return false;
      final last = _lastFired[key];
      return last != null && now.difference(last).inSeconds < secs;
    }

    final userKey = '${rule.id}:${userId ?? ''}';
    if (cooling(rule.id, rule.cooldownSeconds)) return false;
    if (userId != null && cooling(userKey, rule.userCooldownSeconds)) return false;
    if (rule.cooldownSeconds > 0) _lastFired[rule.id] = now;
    if (userId != null && rule.userCooldownSeconds > 0) _lastFired[userKey] = now;
    return true;
  }

  /// Seconds left before [rule] can run again for anyone (0 = ready).
  int cooldownLeft(Rule rule) {
    final last = _lastFired[rule.id];
    if (last == null || rule.cooldownSeconds <= 0) return 0;
    final left = rule.cooldownSeconds - DateTime.now().difference(last).inSeconds;
    return left > 0 ? left : 0;
  }

  /// Values set by "Set a variable" steps, usable as {var:name} anywhere.
  final Map<String, String> variables = {};

  /// Runs a rule's steps in order. Steps before the first "Wait" run right
  /// away; the rest continue after each wait. Also used by the "Test" button.
  void run(Rule rule, {LiveEvent? event, Map<String, String> extra = const {}, int depth = 0}) {
    final u = event?.user;
    final vars = <String, String>{
      if (event != null) ...event.templateVars,
      if (event != null && enrich != null) ...enrich!(event),
      'isMod': '${u?.isModerator ?? false}',
      'isSub': '${u?.isSubscriber ?? false}',
      'isFollower': '${u?.isFollower ?? false}',
      'isOwner': '${u?.isOwner ?? false}',
      if (event != null) 'platformId': event.platform.name,
      ...extra,
    };
    unawaited(_runSteps(rule, event, vars, depth));
  }

  Rule? findRule(String idOrName) {
    final key = idOrName.trim().toLowerCase();
    for (final r in rules) {
      if (r.id == idOrName || r.name.toLowerCase() == key) return r;
    }
    return null;
  }

  Future<void> _runSteps(Rule rule, LiveEvent? event, Map<String, String> vars, int depth) async {
    await _runList(rule, rule.actions, event, vars, depth);
  }

  /// Runs [steps] in order. Returns false when a "Stop here" step ran.
  Future<bool> _runList(Rule rule, List<RuleAction> steps, LiveEvent? event, Map<String, String> vars, int depth) async {
    for (final action in steps) {
      if (!await _runOne(rule, action, event, vars, depth)) return false;
    }
    return true;
  }

  /// True when an If / Otherwise condition holds.
  bool checkCondition(String left, String op, String right) {
    final a = left.trim(), b = right.trim();
    final na = double.tryParse(a), nb = double.tryParse(b);
    if (na != null && nb != null) {
      switch (op) {
        case '>=':
          return na >= nb;
        case '>':
          return na > nb;
        case '<=':
          return na <= nb;
        case '<':
          return na < nb;
        case '!=':
          return na != nb;
        case '==':
        case '':
          return na == nb;
      }
    }
    final x = a.toLowerCase(), y = b.toLowerCase();
    return switch (op) {
      '>=' => x.compareTo(y) >= 0,
      '>' => x.compareTo(y) > 0,
      '<=' => x.compareTo(y) <= 0,
      '<' => x.compareTo(y) < 0,
      '!=' => x != y,
      'contains' => x.contains(y),
      'startsWith' => x.startsWith(y),
      'empty' => a.isEmpty,
      'notEmpty' => a.isNotEmpty,
      _ => x == y,
    };
  }

  Future<bool> _runOne(Rule rule, RuleAction action, LiveEvent? event, Map<String, String> vars, int depth) async {
    final text = renderWith(action.text, vars);
    switch (action.type) {
      case ActionType.speak:
        if (text.trim().isNotEmpty) sink?.speak(text);
        _log('${rule.name}: said "$text"', emoji: '🗣️');
      case ActionType.playSound:
        sink?.playSound(action.target.isEmpty ? 'chime' : action.target);
        _log('${rule.name}: played ${action.target}', emoji: '🔊');
      case ActionType.overlayAlert:
        if (action.target.isNotEmpty || action.extra.isNotEmpty) {
          sink?.overlayAlertWith(text,
              event: event, image: action.target, sound: action.extra, seconds: action.amount <= 1 ? 5 : action.amount);
          if (action.extra.isNotEmpty) sink?.playSound(action.extra);
        } else {
          sink?.overlayAlert(text, event: event);
        }
        _log('${rule.name}: overlay "$text"', emoji: '📺');
      case ActionType.mediaAlert:
        if (action.target.isEmpty) {
          _log('${rule.name}: pick a video / GIF / picture', error: true, emoji: '🎬');
        } else {
          sink?.mediaAlert(action.target, text, action.amount <= 0 ? 6 : action.amount, int.tryParse(action.extra) ?? 1,
              event: event);
          _log('${rule.name}: showed ${action.target}', emoji: '🎬');
        }
      case ActionType.showAlert:
        _alerts.add(AlertMessage(text, ruleName: rule.name));
        _log('${rule.name}: $text', emoji: '🔔');
      case ActionType.addPoints:
        final u = event?.user;
        if (u != null && event != null) {
          sink?.addPoints(u, action.amount, event.platform);
          _log('${rule.name}: +${action.amount} points to ${u.displayName}', emoji: '🍀');
        }
      case ActionType.counter:
        final name = renderWith(action.target, vars).trim().isEmpty ? rule.name : renderWith(action.target, vars).trim();
        counters[name] = switch (action.extra) {
          'set' => action.amount,
          'reset' => 0,
          _ => (counters[name] ?? 0) + action.amount,
        };
        vars['counter:$name'] = '${counters[name]}';
        sink?.engineStateChanged();
        _log('${rule.name}: $name = ${counters[name]}', emoji: '🔢');
      case ActionType.log:
        _log('${rule.name}: $text', emoji: '📝');
      case ActionType.webhook:
        unawaited(_webhook(rule, action, event, text));
      case ActionType.wait:
        final ms = action.amount.clamp(0, 600000);
        if (ms > 0) await Future<void>.delayed(Duration(milliseconds: ms));
      case ActionType.obsScene:
        final err = await sink?.obsScene(renderWith(action.target, vars));
        _log('${rule.name}: ${err ?? 'OBS scene → ${action.target}'}', error: err != null, emoji: '🎥');
      case ActionType.obsSource:
        final err = await sink?.obsSource(renderWith(action.target, vars), action.extra, action.amount);
        final what = switch (action.amount) { 0 => 'hid', 1 => 'showed', _ => 'toggled' };
        _log('${rule.name}: ${err ?? 'OBS $what ${action.target}'}', error: err != null, emoji: '👁️');
      case ActionType.sendChat:
        if (text.trim().isEmpty) break;
        final err = await sink?.sendChatTo(action.target, text, event: event);
        _log('${rule.name}: ${err ?? 'sent "$text"'}', error: err != null, emoji: '💬');
      case ActionType.spinWheel:
        sink?.spinWheel(action.target, event: event);
        _log('${rule.name}: spun the wheel', emoji: '🎡');
      case ActionType.setVariable:
        final name = action.target.trim();
        if (name.isNotEmpty) {
          final cur = double.tryParse(variables[name] ?? '');
          final add = double.tryParse(text.trim());
          // "add" mode: numbers are added to what's already there.
          final value = action.extra == 'add' && add != null
              ? _fmtNum((cur ?? 0) + add)
              : text;
          variables[name] = value;
          vars['var:$name'] = value;
          sink?.engineStateChanged();
          _log('${rule.name}: $name = $value', emoji: '🧮');
        }
      case ActionType.goalAdd:
        sink?.goalAdd(action.target, action.amount);
        _log('${rule.name}: goal +${action.amount}', emoji: '🎯');
      case ActionType.subathonAdd:
        sink?.subathonAdd(action.amount);
        _log('${rule.name}: +${action.amount}s on the subathon timer', emoji: '⏱️');
      case ActionType.runAction:
        final other = findRule(action.target);
        if (other == null || other.id == rule.id || depth >= 5) {
          _log('${rule.name}: can\'t run "${action.target}"', error: true, emoji: '🔗');
        } else {
          await _runSteps(other, event, vars, depth + 1);
        }
      case ActionType.vtubeHotkey:
        final err = await sink?.vtubeHotkey(action.target);
        _log('${rule.name}: ${err ?? 'VTube Studio → ${action.target}'}', error: err != null, emoji: '🧸');
      case ActionType.poll:
        final err = await sink?.startPoll(text, action.amount <= 0 ? 60 : action.amount);
        _log('${rule.name}: ${err ?? 'poll started'}', error: err != null, emoji: '📊');
      case ActionType.streamTitle:
        final err = await sink?.setStreamTitle(action.target, text);
        _log('${rule.name}: ${err ?? 'title → $text'}', error: err != null, emoji: '🏷️');
      // ------------------------------------------------ logic
      case ActionType.ifElse:
        final ok = checkCondition(text, action.extra, renderWith(action.target, vars));
        _log('${rule.name}: if "$text ${action.extra} ${renderWith(action.target, vars)}" → ${ok ? 'yes' : 'no'}', emoji: '🔀');
        if (depth >= 20) return true;
        return _runList(rule, ok ? action.steps : action.elseSteps, event, vars, depth + 1);
      case ActionType.randomPick:
        if (action.steps.isEmpty) break;
        final pick = action.steps[_rnd.nextInt(action.steps.length)];
        _log('${rule.name}: picked "${pick.type.label}"', emoji: '🎲');
        return _runOne(rule, pick, event, vars, depth + 1);
      case ActionType.repeat:
        final times = action.amount.clamp(1, 50);
        for (var i = 0; i < times; i++) {
          vars['loop'] = '${i + 1}';
          if (!await _runList(rule, action.steps, event, vars, depth + 1)) return false;
        }
      case ActionType.stop:
        _log('${rule.name}: stopped', emoji: '🛑');
        return false;
      case ActionType.toggleAction:
        final other = findRule(action.target);
        if (other == null) {
          _log('${rule.name}: can\'t find "${action.target}"', error: true, emoji: '🎚️');
        } else {
          other.enabled = switch (action.amount) { 0 => false, 1 => true, _ => !other.enabled };
          sink?.engineStateChanged();
          _log('${rule.name}: "${other.name}" is now ${other.enabled ? 'on' : 'off'}', emoji: '🎚️');
        }
      // ------------------------------------------------ OBS
      case ActionType.obsText:
        final err = await sink?.obsText(renderWith(action.target, vars), text);
        _log('${rule.name}: ${err ?? 'OBS text ${action.target} → "$text"'}', error: err != null, emoji: '🔤');
      case ActionType.obsFilter:
        final err = await sink?.obsFilter(renderWith(action.target, vars), action.extra, action.amount);
        _log('${rule.name}: ${err ?? 'OBS filter ${action.extra}'}', error: err != null, emoji: '🪄');
      case ActionType.obsMute:
        final err = await sink?.obsMute(renderWith(action.target, vars), action.amount);
        _log('${rule.name}: ${err ?? 'OBS audio ${action.target}'}', error: err != null, emoji: '🔇');
      case ActionType.obsOutput:
        final err = await sink?.obsOutput(action.target.isEmpty ? 'record' : action.target, action.amount);
        _log('${rule.name}: ${err ?? 'OBS ${action.target}'}', error: err != null, emoji: '⏺️');
      // ------------------------------------------------ viewers / PC
      case ActionType.moderate:
        final err = await sink?.moderateViewer(action.target.isEmpty ? 'timeout' : action.target, action.amount, event);
        _log('${rule.name}: ${err ?? '${action.target} ${event?.user?.displayName ?? ''}'}', error: err != null, emoji: '🛡️');
      case ActionType.pressKeys:
        final err = await sink?.pressKeys(action.text);
        _log('${rule.name}: ${err ?? 'pressed ${action.text}'}', error: err != null, emoji: '⌨️');
      case ActionType.openUrl:
        // Programs/paths are used as typed (never with chat text in them).
        final target = action.text.trim().toLowerCase().startsWith('http') ? text.trim() : action.text.trim();
        final err = await sink?.openUrl(target);
        _log('${rule.name}: ${err ?? 'opened $target'}', error: err != null, emoji: '🌍');
      case ActionType.writeFile:
        final err = await sink?.writeFile(action.target, text, append: action.extra == 'append');
        _log('${rule.name}: ${err ?? 'wrote to ${action.target}'}', error: err != null, emoji: '📄');
    }
    return true;
  }

  static String _fmtNum(double v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

  /// [render] plus {var:name}, {counter:name} and {random:1-100}.
  String renderWith(String template, Map<String, String> vars) =>
      template.replaceAllMapped(RegExp(r'\{([\w:.\-]+)\}'), (m) {
        final key = m[1]!;
        final v = vars[key];
        if (v != null) return v;
        if (key.startsWith('var:')) return variables[key.substring(4)] ?? '';
        if (key.startsWith('counter:')) return '${counters[key.substring(8)] ?? 0}';
        if (key.startsWith('random:')) {
          final parts = key.substring(7).split('-');
          final lo = int.tryParse(parts.first) ?? 1;
          final hi = parts.length > 1 ? (int.tryParse(parts[1]) ?? 100) : 100;
          return '${lo + _rnd.nextInt((hi - lo).abs() + 1)}';
        }
        return m[0]!;
      });

  final _rnd = Random();

  Future<void> _webhook(Rule rule, RuleAction action, LiveEvent? event, String note) async {
    final uri = Uri.tryParse(action.target);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      _log('${rule.name}: webhook URL is invalid', error: true, emoji: '🌐');
      return;
    }
    try {
      final res = await _http
          .post(uri,
              headers: {'content-type': 'application/json'},
              body: jsonEncode({'rule': rule.name, 'note': note, 'event': event?.toJson()}))
          .timeout(const Duration(seconds: 8));
      _log('${rule.name}: webhook ${res.statusCode}', error: res.statusCode >= 400, emoji: '🌐');
    } catch (e) {
      _log('${rule.name}: webhook failed ($e)', error: true, emoji: '🌐');
    }
  }

  static String render(String template, Map<String, String> vars) =>
      template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => vars[m[1]] ?? m[0]!);

  void _log(String text, {bool error = false, String emoji = '⚡'}) {
    if (!_activity.isClosed) _activity.add(ActivityEntry(text, isError: error, emoji: emoji));
  }

  Future<void> dispose() async {
    await _alerts.close();
    await _activity.close();
    _http.close();
  }
}
