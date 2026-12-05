import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../automation/automation_engine.dart';
import '../../automation/rule.dart';
import '../../core/app_mode.dart';
import '../../core/live_event.dart';
import '../../features/community.dart';
import '../../features/sound/sound_service.dart';
import '../../features/studio/media_library.dart';
import '../../features/uploads.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'actions_screen.dart' show openFolder;

/// The action builder: ① When (triggers) · ② Do these steps · ③ Settings & test.
/// Three columns on a PC, three tabs on a phone. Everything is plain English.
class ActionBuilderPage extends StatefulWidget {
  const ActionBuilderPage({super.key, this.rule, required this.state});
  final Rule? rule;
  final AppState state;

  @override
  State<ActionBuilderPage> createState() => _ActionBuilderPageState();
}

// ============================================================ drafts
class TriggerDraft {
  TriggerDraft(Trigger t)
      : type = t.type,
        text = TextEditingController(text: t.text),
        number = TextEditingController(text: t.number == 0 && t.type.needsNumber ? _defNumber(t.type) : '${t.number}'),
        max = TextEditingController(text: t.maxNumber > 0 ? '${t.maxNumber}' : ''),
        platforms = {...t.platforms};

  TriggerType type;
  final TextEditingController text, number, max;
  Set<PlatformId> platforms;

  static String _defNumber(TriggerType t) => switch (t) {
        TriggerType.likeMilestone => '1000',
        TriggerType.giftMinCoins => '100',
        TriggerType.viewerMilestone => '50',
        TriggerType.timer => '10',
        _ => '0',
      };

  Trigger build() => Trigger(
        type: type,
        text: text.text.trim(),
        number: int.tryParse(number.text.trim()) ?? 0,
        maxNumber: type == TriggerType.giftMinCoins ? (int.tryParse(max.text.trim()) ?? 0) : 0,
        platforms: platforms,
      );

  void dispose() {
    text.dispose();
    number.dispose();
    max.dispose();
  }
}

class StepDraft {
  StepDraft(this.type, {String text = '', String target = '', int amount = 1, String extra = '', List<StepDraft>? steps, List<StepDraft>? elseSteps})
      : text = TextEditingController(text: text),
        target = TextEditingController(text: target),
        amount = TextEditingController(text: '$amount'),
        extra = TextEditingController(text: extra),
        secs = TextEditingController(text: _secs(amount)),
        steps = steps ?? [],
        elseSteps = elseSteps ?? [];

  factory StepDraft.from(RuleAction a) => StepDraft(a.type,
      text: a.text,
      target: a.target,
      amount: a.amount,
      extra: a.extra,
      steps: [for (final s in a.steps) StepDraft.from(s)],
      elseSteps: [for (final s in a.elseSteps) StepDraft.from(s)]);

  /// A new block with friendly starting values.
  factory StepDraft.fresh(ActionType t) => switch (t) {
        ActionType.playSound => StepDraft(t, target: 'chime'),
        ActionType.speak => StepDraft(t, text: 'Thank you {nickname}!'),
        ActionType.overlayAlert => StepDraft(t, text: '{nickname} 🍀', amount: 5),
        ActionType.mediaAlert => StepDraft(t, amount: 6, extra: '1'),
        ActionType.wait => StepDraft(t, amount: 2000),
        ActionType.obsSource => StepDraft(t, amount: 2),
        ActionType.obsFilter => StepDraft(t, amount: 2),
        ActionType.obsMute => StepDraft(t, amount: 2),
        ActionType.obsOutput => StepDraft(t, target: 'record', amount: 2),
        ActionType.sendChat => StepDraft(t, text: 'Thanks {nickname}!'),
        ActionType.ifElse => StepDraft(t, text: '{coins}', extra: '>=', target: '100'),
        ActionType.repeat => StepDraft(t, amount: 3),
        ActionType.toggleAction => StepDraft(t, amount: 2),
        ActionType.moderate => StepDraft(t, target: 'timeout', amount: 60),
        ActionType.counter => StepDraft(t, target: 'my counter', amount: 1),
        ActionType.setVariable => StepDraft(t, target: 'myVariable', text: '{nickname}'),
        ActionType.writeFile => StepDraft(t, target: 'last-gifter.txt', text: '{nickname}'),
        ActionType.pressKeys => StepDraft(t, text: 'ctrl+shift+f1'),
        ActionType.poll => StepDraft(t, amount: 60),
        _ => StepDraft(t),
      };

  ActionType type;
  final TextEditingController text, target, amount, extra, secs;
  final List<StepDraft> steps, elseSteps;
  bool open = true;

  static String _secs(int ms) {
    final s = ms / 1000;
    return s == s.roundToDouble() ? '${s.toInt()}' : s.toStringAsFixed(1);
  }

  int get amountValue => int.tryParse(amount.text.trim()) ?? 1;

  RuleAction build() => RuleAction(
        type: type,
        text: text.text,
        target: target.text.trim(),
        amount: type == ActionType.wait
            ? ((double.tryParse(secs.text.trim().replaceAll(',', '.')) ?? 1) * 1000).round()
            : amountValue,
        extra: extra.text.trim(),
        steps: [for (final s in steps) s.build()],
        elseSteps: [for (final s in elseSteps) s.build()],
      );

  StepDraft copy() => StepDraft.from(build())..open = true;

  void dispose() {
    for (final c in [text, target, amount, extra, secs]) {
      c.dispose();
    }
    for (final s in [...steps, ...elseSteps]) {
      s.dispose();
    }
  }
}

// ============================================================ If / Otherwise presets
class _Check {
  const _Check(this.id, this.label, this.left, {this.yesNo = false, this.needsName = false, this.chance = false, this.platform = false});
  final String id, label, left;
  final bool yesNo, needsName, chance, platform;
}

const _checks = [
  _Check('coins', 'Gift value (coins)', '{coins}'),
  _Check('count', 'How many gifts', '{count}'),
  _Check('gift', 'Gift name', '{gift}'),
  _Check('message', 'Chat message', '{comment}'),
  _Check('arg1', 'Word after the command', '{arg1}'),
  _Check('mod', 'Viewer is a mod', '{isMod}', yesNo: true),
  _Check('sub', 'Viewer is a sub / member', '{isSub}', yesNo: true),
  _Check('follower', 'Viewer follows you', '{isFollower}', yesNo: true),
  _Check('points', 'Viewer\'s points', '{points}'),
  _Check('platform', 'Platform', '{platformId}', platform: true),
  _Check('counter', 'A counter', '{counter:', needsName: true),
  _Check('var', 'A variable', '{var:', needsName: true),
  _Check('chance', 'Random chance', '{random:1-100}', chance: true),
  _Check('viewers', 'Viewers watching', '{viewers}'),
  _Check('custom', 'Something else (advanced)', ''),
];

const _ops = [
  ('>=', 'is at least'),
  ('>', 'is more than'),
  ('==', 'is'),
  ('!=', 'is not'),
  ('<', 'is less than'),
  ('<=', 'is at most'),
  ('contains', 'contains'),
  ('startsWith', 'starts with'),
  ('empty', 'is empty'),
  ('notEmpty', 'is not empty'),
];

_Check _checkOf(String left) {
  final l = left.trim();
  for (final c in _checks) {
    if (c.left.isEmpty) continue;
    if (c.needsName ? l.startsWith(c.left) && l.endsWith('}') : l == c.left) return c;
  }
  return _checks.last;
}

String _nameIn(String left) {
  final m = RegExp(r'^\{(?:counter|var):(.+)\}$').firstMatch(left.trim());
  return m?[1] ?? '';
}

// ============================================================ plain-English summaries
String describeStep(StepDraft d, AppState st) {
  String q(String s) => s.trim().isEmpty ? '…' : '"${s.trim()}"';
  final a = d.amountValue;
  return switch (d.type) {
    ActionType.playSound => 'Play sound ${q(SoundService.info(d.target.text).label)}',
    ActionType.speak => 'Say ${q(d.text.text)}',
    ActionType.overlayAlert => 'Show alert ${q(d.text.text)}${d.target.text.isNotEmpty ? ' with ${d.target.text}' : ''}',
    ActionType.mediaAlert => 'Show ${d.target.text.isEmpty ? 'a video / picture' : q(d.target.text)} on stream',
    ActionType.showAlert => 'Pop up ${q(d.text.text)} in Leafious',
    ActionType.addPoints => 'Give the viewer $a points',
    ActionType.counter => switch (d.extra.text) {
        'set' => 'Set counter ${q(d.target.text)} to $a',
        'reset' => 'Reset counter ${q(d.target.text)} to 0',
        _ => '${a < 0 ? 'Take ${-a} from' : 'Add $a to'} counter ${q(d.target.text)}',
      },
    ActionType.webhook => 'Call webhook ${q(d.target.text)}',
    ActionType.log => 'Write ${q(d.text.text)} in the activity log',
    ActionType.wait => 'Wait ${d.secs.text.trim().isEmpty ? '1' : d.secs.text.trim()} second${d.secs.text.trim() == '1' ? '' : 's'}',
    ActionType.obsScene => 'Switch OBS to scene ${q(d.target.text)}',
    ActionType.obsSource => '${const ['Hide', 'Show', 'Toggle'][a.clamp(0, 2)]} OBS source ${q(d.target.text)}',
    ActionType.sendChat => 'Reply in chat: ${q(d.text.text)}',
    ActionType.spinWheel => 'Spin ${st.wheels.where((w) => w.id == d.target.text).map((w) => q(w.name)).firstOrNull ?? 'a wheel'}',
    ActionType.setVariable => '${d.extra.text == 'add' ? 'Add ${q(d.text.text)} to' : 'Set'} variable ${q(d.target.text)}${d.extra.text == 'add' ? '' : ' to ${q(d.text.text)}'}',
    ActionType.goalAdd => 'Add $a to a goal',
    ActionType.subathonAdd => 'Add $a seconds to the subathon',
    ActionType.runAction => 'Run action ${q(st.engine.findRule(d.target.text)?.name ?? '')}',
    ActionType.vtubeHotkey => 'VTube Studio hotkey ${q(d.target.text)}',
    ActionType.poll => 'Start a poll: ${q(d.text.text)}',
    ActionType.streamTitle => 'Change stream title to ${q(d.text.text)}',
    ActionType.ifElse => 'If ${_conditionText(d)}',
    ActionType.randomPick => 'Pick one of these at random (${d.steps.length})',
    ActionType.repeat => 'Repeat these $a time${a == 1 ? '' : 's'}',
    ActionType.stop => 'Stop here (skip the rest)',
    ActionType.toggleAction =>
      '${const ['Turn off', 'Turn on', 'Switch'][a.clamp(0, 2)]} action ${q(st.engine.findRule(d.target.text)?.name ?? '')}',
    ActionType.obsText => 'Set OBS text ${q(d.target.text)} to ${q(d.text.text)}',
    ActionType.obsFilter => '${const ['Turn off', 'Turn on', 'Toggle'][a.clamp(0, 2)]} filter ${q(d.extra.text)} on ${q(d.target.text)}',
    ActionType.obsMute => '${const ['Unmute', 'Mute', 'Toggle mute on'][a.clamp(0, 2)]} ${q(d.target.text)}',
    ActionType.obsOutput => d.target.text == 'replay'
        ? 'Save the OBS replay'
        : '${const ['Stop', 'Start', 'Toggle'][a.clamp(0, 2)]} OBS ${switch (d.target.text) { 'stream' => 'streaming', 'virtualcam' => 'virtual camera', _ => 'recording' }}',
    ActionType.moderate => switch (d.target.text) {
        'ban' => 'Ban the viewer',
        'delete' => 'Delete their message',
        _ => 'Time out the viewer for ${a}s',
      },
    ActionType.pressKeys => 'Press ${q(d.text.text)}',
    ActionType.openUrl => 'Open ${q(d.text.text)}',
    ActionType.writeFile => '${d.extra.text == 'append' ? 'Add' : 'Write'} ${q(d.text.text)} ${d.extra.text == 'append' ? 'to' : 'in'} ${q(d.target.text)}',
  };
}

String _conditionText(StepDraft d) {
  final c = _checkOf(d.text.text);
  final value = d.target.text.trim();
  if (c.yesNo) return '${c.label.toLowerCase()}${value == 'false' ? ' — NO' : ''}';
  if (c.chance) return '$value% chance';
  final what = c.needsName ? '${c.label.toLowerCase().replaceFirst('a ', '')} "${_nameIn(d.text.text)}"' : c.id == 'custom' ? '"${d.text.text}"' : c.label.toLowerCase();
  final op = _ops.firstWhere((o) => o.$1 == d.extra.text, orElse: () => _ops[2]).$2;
  if (d.extra.text == 'empty' || d.extra.text == 'notEmpty') return '$what $op';
  return '$what $op "${c.platform ? (PlatformId.values.asNameMap()[value]?.label ?? value) : value}"';
}

Color _groupColor(StepGroup g) => switch (g) {
      StepGroup.soundVoice => LD.neon,
      StepGroup.onScreen => LD.cyan,
      StepGroup.obs => LD.purple,
      StepGroup.chatViewers => LD.pink,
      StepGroup.logic => LD.gold,
      StepGroup.counters => LD.lime,
      StepGroup.pcApps => LD.muted,
    };

// ============================================================ page
class _ActionBuilderPageState extends State<ActionBuilderPage> {
  late final TextEditingController _name;
  late final TextEditingController _cool;
  late final TextEditingController _userCool;
  late List<TriggerDraft> _triggers;
  late List<StepDraft> _steps;
  late bool _enabled;
  late Audience _audience;
  bool _moreTriggers = false;
  StepGroup _group = StepGroup.soundVoice;
  Audience _testAs = Audience.everyone;
  final List<ActivityEntry> _log = [];
  StreamSubscription<ActivityEntry>? _logSub;
  bool _dirty = false;

  AppState get st => widget.state;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    _name = TextEditingController(text: r?.name ?? '');
    _cool = TextEditingController(text: '${r?.cooldownSeconds ?? 0}');
    _userCool = TextEditingController(text: '${r?.userCooldownSeconds ?? 0}');
    _triggers = [for (final t in r?.triggers ?? const <Trigger>[]) TriggerDraft(t)];
    _steps = [for (final a in r?.actions ?? const <RuleAction>[]) StepDraft.from(a)..open = false];
    _enabled = r?.enabled ?? true;
    _audience = r?.audience ?? Audience.everyone;
    _logSub = st.engine.activity.listen((e) {
      final name = _name.text.trim().isEmpty ? 'New action' : _name.text.trim();
      if (!e.text.startsWith('$name:')) return;
      if (!mounted) return;
      setState(() {
        _log.insert(0, e);
        if (_log.length > 30) _log.removeLast();
      });
    });
  }

  @override
  void dispose() {
    _logSub?.cancel();
    for (final c in [_name, _cool, _userCool]) {
      c.dispose();
    }
    for (final t in _triggers) {
      t.dispose();
    }
    for (final s in _steps) {
      s.dispose();
    }
    super.dispose();
  }

  /// Redraw without marking the action as changed (opening / closing blocks).
  void refresh(VoidCallback f) => setState(f);

  void _touch(VoidCallback f) => setState(() {
        f();
        _dirty = true;
      });

  Rule _build() {
    final triggers = [for (final t in _triggers) t.build()];
    final name = _name.text.trim().isNotEmpty
        ? _name.text.trim()
        : triggers.isNotEmpty
            ? triggers.first.describe()
            : 'New action';
    return Rule(
      id: widget.rule?.id,
      name: name,
      enabled: _enabled,
      triggers: triggers,
      actions: [for (final s in _steps) s.build()],
      cooldownSeconds: int.tryParse(_cool.text.trim()) ?? 0,
      userCooldownSeconds: int.tryParse(_userCool.text.trim()) ?? 0,
      audience: _audience,
    );
  }

  void _save() {
    if (_triggers.isEmpty) {
      _snack('Add at least one trigger in "① When this happens".');
      return;
    }
    if (_steps.isEmpty) {
      _snack('Add at least one step in "② Do these steps".');
      return;
    }
    if (_name.text.trim().isEmpty) _name.text = _build().name;
    st.saveRule(_build());
    Navigator.pop(context);
  }

  void _test() {
    if (_triggers.isEmpty) {
      _snack('Add a trigger first, then test it.');
      return;
    }
    if (_name.text.trim().isEmpty) _name.text = _build().name;
    st.testRule(_build(), role: _testAs);
    _snack('Testing "${_name.text.trim()}"… watch the log and your overlays.');
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LD.bg2,
        title: const Text('Save your changes?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Don\'t save')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'stay'), child: const Text('Keep editing')),
          NeonButton(label: 'Save', onPressed: () => Navigator.pop(ctx, 'save')),
        ],
      ),
    );
    if (r == 'save') {
      _save();
      return false;
    }
    return r == 'discard';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: LD.bg,
        appBar: AppBar(
          backgroundColor: LD.bg2,
          title: GradientText(widget.rule == null ? 'New action' : 'Edit action', style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            TextButton.icon(
              onPressed: _test,
              icon: const Icon(Icons.play_arrow_rounded, color: LD.lime),
              label: const Text('Test', style: TextStyle(color: LD.lime, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: NeonButton(label: 'Save', icon: Icons.check_rounded, onPressed: _save),
            ),
          ],
        ),
        body: LayoutBuilder(builder: (context, c) {
          if (c.maxWidth >= 1100) {
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: 340, child: _column(_whenColumn())),
              const VerticalDivider(width: 1, color: LD.surface2),
              Expanded(child: _column(_stepsColumn())),
              const VerticalDivider(width: 1, color: LD.surface2),
              SizedBox(width: 340, child: _column(_settingsColumn())),
            ]);
          }
          return DefaultTabController(
            length: 3,
            child: Column(children: [
              const TabBar(
                indicatorColor: LD.neon,
                labelColor: LD.neon,
                unselectedLabelColor: LD.muted,
                tabs: [Tab(text: '① When'), Tab(text: '② Do'), Tab(text: '③ Settings')],
              ),
              Expanded(
                child: TabBarView(children: [
                  _column(_whenColumn()),
                  _column(_stepsColumn()),
                  _column(_settingsColumn()),
                ]),
              ),
            ]),
          );
        }),
      ),
    );
  }

  Widget _column(List<Widget> children) =>
      ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 60), children: children);

  Widget _header(String n, String title, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LD.neonGradient),
              child: Text(n, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 6),
          Text(hint, style: const TextStyle(color: LD.muted, fontSize: 13)),
        ]),
      );

  // ---------------------------------------------------------- ① WHEN
  static const _mainTriggers = [
    (TriggerType.chatCommand, 'Chat command', 'Someone types !lionking'),
    (TriggerType.anyGift, 'Gift', 'Any gift, one gift, or by coins'),
    (TriggerType.follow, 'New follower', 'Someone follows you'),
    (TriggerType.likeMilestone, 'Like milestone', 'Every 1,000 likes…'),
    (TriggerType.hotkey, 'Hotkey', 'You press a key combo'),
  ];

  bool _isGift(TriggerType t) => t == TriggerType.anyGift || t == TriggerType.specificGift || t == TriggerType.giftMinCoins;

  List<Widget> _whenColumn() => [
        _header('1', 'When this happens', 'Pick what starts this action. Add more than one if you like: any of them will start it.'),
        for (var i = 0; i < _triggers.length; i++) ...[
          if (i > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Center(child: Text('— OR —', style: TextStyle(color: LD.muted, fontWeight: FontWeight.w800)))),
          _triggerCard(i),
        ],
        const SizedBox(height: 14),
        Text(_triggers.isEmpty ? 'Tap one to start:' : 'Add another trigger:', style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final (type, title, sub) in _mainTriggers)
          if (AppMode.isDesktop || type.onMobile)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: NeonCard(
              color: LD.purple,
              glow: .2,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => _touch(() => _triggers.add(TriggerDraft(Trigger(type: type, number: int.parse(TriggerDraft._defNumber(type)))))),
              child: Row(children: [
                Text(type.emoji, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    Text(sub, style: const TextStyle(color: LD.muted, fontSize: 12)),
                  ]),
                ),
                const Icon(Icons.add_circle_rounded, color: LD.neon),
              ]),
            ),
          ),
        TextButton.icon(
          onPressed: () => setState(() => _moreTriggers = !_moreTriggers),
          icon: Icon(_moreTriggers ? Icons.expand_less_rounded : Icons.expand_more_rounded),
          label: Text(_moreTriggers ? 'Fewer triggers' : AppMode.isMobile ? 'More triggers (share, subscriber, raid, timer…)' : 'More triggers (share, subscriber, raid, timer, tips…)'),
        ),
        if (_moreTriggers)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in TriggerType.values)
              if (!_mainTriggers.any((m) => m.$1 == t) && !_isGift(t) && (AppMode.isDesktop || t.onMobile))
                ActionChip(
                  avatar: Text(t.emoji),
                  label: Text(t.label),
                  onPressed: () => _touch(() => _triggers.add(TriggerDraft(Trigger(type: t, number: int.parse(TriggerDraft._defNumber(t)))))),
                ),
          ]),
      ];

  Widget _triggerCard(int i) {
    final t = _triggers[i];
    Widget numField(String label) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(
            controller: t.number,
            keyboardType: TextInputType.number,
            onChanged: (_) => _dirty = true,
            decoration: InputDecoration(labelText: label, isDense: true),
          ),
        );
    Widget txtField(String label, String hint) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(
            controller: t.text,
            onChanged: (_) => setState(() => _dirty = true),
            decoration: InputDecoration(labelText: label, hintText: hint, isDense: true),
          ),
        );
    final fields = <Widget>[
      if (_isGift(t.type)) ...[
        const SizedBox(height: 8),
        SegmentedButton<TriggerType>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: TriggerType.anyGift, label: Text('Any')),
            ButtonSegment(value: TriggerType.specificGift, label: Text('One gift')),
            ButtonSegment(value: TriggerType.giftMinCoins, label: Text('By coins')),
          ],
          selected: {t.type},
          onSelectionChanged: (v) => _touch(() => t.type = v.first),
        ),
        if (t.type == TriggerType.specificGift) txtField('Gift name', 'e.g. Lion, Rose, Galaxy'),
        if (t.type == TriggerType.giftMinCoins) ...[
          numField('From (coins)'),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: t.max,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Up to (coins) — empty = no limit', isDense: true),
            ),
          ),
        ],
      ],
      if (t.type == TriggerType.chatCommand) ...[
        txtField('Command', 'lionking  (add more with commas: lionking, lk)'),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Viewers type !lionking. Words after it become {args}, {arg1}, {target}.', style: TextStyle(color: LD.muted, fontSize: 12)),
        ),
      ],
      if (t.type == TriggerType.chatKeyword) txtField('Word or phrase', 'e.g. hello'),
      if (t.type == TriggerType.hotkey) txtField('Keys', 'e.g. ctrl+shift+1 or f13'),
      if (t.type == TriggerType.likeMilestone) numField('Every how many likes'),
      if (t.type == TriggerType.viewerMilestone) numField('When viewers reach'),
      if (t.type == TriggerType.timer) numField('Every how many minutes (while live)'),
      if (t.type == TriggerType.midi) numField('MIDI note (Settings → Hotkeys & MIDI shows the last pad you pressed)'),
      if (t.type == TriggerType.tip) numField('Smallest tip (0 = any)'),
      if (t.type == TriggerType.streamDeck)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SelectableText(
            'Stream Deck / Touch Portal: open this link in the background:\nhttp://127.0.0.1:${st.overlay.port}/api/run?action=${Uri.encodeComponent(_name.text.trim().isEmpty ? 'My action' : _name.text.trim())}',
            style: const TextStyle(color: LD.lime, fontSize: 12),
          ),
        ),
      if (!t.type.isManual && t.type != TriggerType.timer) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Text('On:', style: TextStyle(color: LD.muted, fontSize: 12)),
          FilterChip(
            label: const Text('All platforms'),
            selected: t.platforms.isEmpty,
            onSelected: (_) => _touch(() => t.platforms = {}),
          ),
          for (final p in PlatformId.values)
            FilterChip(
              label: Text(p.label),
              selected: t.platforms.contains(p),
              onSelected: (on) => _touch(() => on ? t.platforms.add(p) : t.platforms.remove(p)),
            ),
        ]),
      ],
    ];
    return NeonCard(
      color: LD.neon,
      glow: .25,
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(t.type.emoji, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_isGift(t.type) ? 'Gift' : t.type.label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: () => _touch(() => _triggers.removeAt(i).dispose()),
            icon: const Icon(Icons.close_rounded, color: LD.muted),
          ),
        ]),
        Padding(padding: const EdgeInsets.only(right: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: fields)),
      ]),
    );
  }

  // ---------------------------------------------------------- ② STEPS
  List<Widget> _stepsColumn() => [
        _header('2', 'Do these steps', 'They run top to bottom. Tap a block below to add it, or drag it into the list. Drag ⠿ to reorder.'),
        _palette(),
        const SizedBox(height: 14),
        _StepList(
          list: _steps,
          depth: 0,
          builder: this,
          emptyText: 'No steps yet. Tap a block above (for example 🔊 Play sound).',
        ),
      ];

  Widget _palette() => NeonCard(
        color: LD.surface2,
        glow: 0,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final g in StepGroup.values)
                if (AppMode.isDesktop || g.onMobile)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${g.emoji} ${g.label}'),
                    selected: _group == g,
                    selectedColor: _groupColor(g).withValues(alpha: .25),
                    onSelected: (_) => setState(() => _group = g),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in ActionType.values)
              if (t.group == _group && (AppMode.isDesktop || t.onMobile)) _paletteBlock(t, () => _touch(() => _steps.add(StepDraft.fresh(t)))),
          ]),
        ]),
      );

  Widget _paletteBlock(ActionType t, VoidCallback onTap) {
    final chip = Material(
      color: _groupColor(t.group).withValues(alpha: .14),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _groupColor(t.group).withValues(alpha: .6)),
          ),
          child: Text('${t.emoji}  ${t.label}', style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
    );
    return Draggable<ActionType>(
      data: t,
      feedback: Material(color: Colors.transparent, child: Opacity(opacity: .9, child: chip)),
      childWhenDragging: Opacity(opacity: .4, child: chip),
      child: chip,
    );
  }

  /// Flat picker for adding a step inside If / Random / Repeat blocks.
  Future<ActionType?> _pickStep() => showModalBottomSheet<ActionType>(
        context: context,
        backgroundColor: LD.bg2,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Add a step', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              for (final g in StepGroup.values)
                if (AppMode.isDesktop || g.onMobile) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 6),
                  child: Text('${g.emoji} ${g.label}', style: TextStyle(color: _groupColor(g), fontWeight: FontWeight.w800)),
                ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in ActionType.values)
                    if (t.group == g && (AppMode.isDesktop || t.onMobile))
                      ActionChip(label: Text('${t.emoji} ${t.label}'), onPressed: () => Navigator.pop(ctx, t)),
                ]),
              ],
            ]),
          ),
        ),
      );

  // ---------------------------------------------------------- ③ SETTINGS
  List<Widget> _settingsColumn() {
    final viewerTriggers = _triggers.any((t) => !t.type.isManual && t.type != TriggerType.timer);
    return [
      _header('3', 'Settings & test', 'Name it, choose who can use it, and try it out.'),
      TextField(
        controller: _name,
        onChanged: (_) => setState(() => _dirty = true),
        decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Lion King'),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _enabled,
        onChanged: (v) => _touch(() => _enabled = v),
        title: Text(_enabled ? 'On' : 'Off', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text('Turn it off to pause it without deleting it.'),
      ),
      if (viewerTriggers) ...[
        const SizedBox(height: 6),
        const Text('Who can set it off', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final a in Audience.values)
            ChoiceChip(label: Text(a.label), selected: _audience == a, onSelected: (_) => _touch(() => _audience = a)),
        ]),
        const SizedBox(height: 4),
        const Text('You always can. Mods/subs come from Twitch, YouTube, Kick and Velora; TikTok tells us followers.',
            style: TextStyle(color: LD.muted, fontSize: 12)),
      ],
      const SizedBox(height: 16),
      const Text('Cooldown (so it can\'t be spammed)', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _cool,
            keyboardType: TextInputType.number,
            onChanged: (_) => _dirty = true,
            decoration: const InputDecoration(labelText: 'Everyone (sec)', isDense: true),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _userCool,
            keyboardType: TextInputType.number,
            onChanged: (_) => _dirty = true,
            decoration: const InputDecoration(labelText: 'Same viewer (sec)', isDense: true),
          ),
        ),
      ]),
      const SizedBox(height: 20),
      NeonCard(
        color: LD.lime,
        glow: .25,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('▶ Try it', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 4),
          const Text('Fakes your trigger (like someone typing the command) and runs the steps for real: sounds, voice, OBS and overlays.',
              style: TextStyle(color: LD.muted, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            const Text('Test as:', style: TextStyle(color: LD.muted)),
            for (final a in const [Audience.everyone, Audience.subscribers, Audience.moderators])
              ChoiceChip(
                label: Text(a == Audience.everyone ? 'Viewer' : a == Audience.subscribers ? 'Sub' : 'Mod'),
                selected: _testAs == a,
                onSelected: (_) => setState(() => _testAs = a),
              ),
          ]),
          const SizedBox(height: 8),
          NeonButton(label: 'Test it now', icon: Icons.play_arrow_rounded, onPressed: _test),
          const SizedBox(height: 10),
          if (_log.isEmpty)
            const Text('What happens shows up here.', style: TextStyle(color: LD.muted, fontSize: 12))
          else
            for (final e in _log.take(12))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${e.emoji} ${e.text.substring(e.text.indexOf(':') + 1).trim()}',
                    style: TextStyle(fontSize: 12, color: e.isError ? LD.red : LD.text)),
              ),
        ]),
      ),
      const SizedBox(height: 16),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Fill-in words', style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text('Tap one to copy it, then paste it into any text.', style: TextStyle(fontSize: 12, color: LD.muted)),
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (tag, what) in const [
              ('{nickname}', 'viewer\'s name'),
              ('{user}', 'username'),
              ('{args}', 'words after the command'),
              ('{arg1}', '1st word after it'),
              ('{target}', '@name they typed'),
              ('{comment}', 'chat message'),
              ('{gift}', 'gift name'),
              ('{count}', 'how many'),
              ('{coins}', 'coins'),
              ('{points}', 'viewer\'s points'),
              ('{viewers}', 'viewers now'),
              ('{milestone}', 'likes milestone'),
              ('{platform}', 'TikTok, Twitch…'),
              ('{counter:name}', 'a counter'),
              ('{var:name}', 'a variable'),
              ('{random:1-100}', 'random number'),
              ('{loop}', 'repeat number'),
            ])
              Tooltip(
                message: what,
                child: ActionChip(
                  label: Text(tag, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: tag));
                    _snack('Copied $tag ($what)');
                  },
                ),
              ),
          ]),
        ],
      ),
      if (widget.rule != null) ...[
        const SizedBox(height: 20),
        TextButton.icon(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: LD.bg2,
                title: Text('Delete "${widget.rule!.name}"?'),
                content: const Text('This can\'t be undone.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: LD.red))),
                ],
              ),
            );
            if (ok == true && mounted) {
              st.deleteRule(widget.rule!);
              _dirty = false;
              if (mounted) Navigator.pop(context);
            }
          },
          icon: const Icon(Icons.delete_outline_rounded, color: LD.red),
          label: const Text('Delete this action', style: TextStyle(color: LD.red)),
        ),
      ],
    ];
  }

  // ---------------------------------------------------------- step fields
  Widget _f(StepDraft d, TextEditingController c, String label, {bool number = false, String? hint, int lines = 1}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          controller: c,
          minLines: 1,
          maxLines: lines,
          keyboardType: number ? const TextInputType.numberWithOptions(signed: true, decimal: true) : null,
          onChanged: (_) => setState(() => _dirty = true),
          decoration: InputDecoration(labelText: label, hintText: hint, isDense: true),
        ),
      );

  Widget _pick(TextEditingController c, String label, List<(String, String)> options) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DropdownButtonFormField<String>(
          key: ValueKey('$label${c.hashCode}${options.length}'),
          initialValue: options.any((o) => o.$1 == c.text) ? c.text : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: label, isDense: true),
          dropdownColor: LD.surface2,
          items: [for (final o in options) DropdownMenuItem(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => _touch(() => c.text = v ?? ''),
        ),
      );

  Widget _segment(TextEditingController c, List<(String, String)> options) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in options)
            ChoiceChip(label: Text(o.$2), selected: c.text == o.$1, onSelected: (_) => _touch(() => c.text = o.$1)),
        ]),
      );

  Widget _btn(String label, IconData icon, Future<void> Function() onTap) =>
      TextButton.icon(onPressed: () => onTap(), icon: Icon(icon, size: 18), label: Text(label));

  Future<void> _obsList(TextEditingController into, Future<List<String>> Function() load, String title) async {
    try {
      final list = await load();
      if (!mounted) return;
      final chosen = await _choose(title, list);
      if (chosen != null) _touch(() => into.text = chosen);
    } catch (e) {
      _snack('$e'.replaceFirst('Bad state: ', ''));
    }
  }

  Future<String?> _choose(String title, List<String> items) => showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          backgroundColor: LD.bg2,
          title: Text(title),
          children: [
            if (items.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Nothing found.')),
            for (final s in items) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, s), child: Text(s)),
          ],
        ),
      );

  Widget _soundPicker(TextEditingController c, {bool optional = false}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (optional) ChoiceChip(label: const Text('No sound'), selected: c.text.isEmpty, onSelected: (_) => _touch(() => c.text = '')),
          for (final s in SoundService.library)
            ChoiceChip(
              label: Text('${s.emoji} ${s.label}'),
              selected: (c.text.isEmpty && !optional ? 'chime' : c.text) == s.id,
              onSelected: (_) {
                _touch(() => c.text = s.id);
                st.playSound(s.id);
              },
            ),
          if (AppMode.isDesktop) ActionChip(
            avatar: const Icon(Icons.upload_rounded, size: 18, color: LD.neon),
            label: const Text('Upload your own'),
            onPressed: () async {
              final ids = await Uploads.sounds();
              if (ids.isNotEmpty) {
                _touch(() => c.text = ids.first);
                st.playSound(ids.first);
                _snack('Added ${ids.length} sound${ids.length == 1 ? '' : 's'}');
              }
            },
          ),
        ]),
      ]);

  Widget _mediaPicker(TextEditingController c, {required String label, bool optional = false}) => FutureBuilder<List<String>>(
        future: MediaLibrary.list(),
        builder: (context, snap) {
          final files = snap.data ?? const <String>[];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (files.isNotEmpty)
              _pick(c, label, [if (optional) ('', 'None'), for (final f in files) (f, '${MediaLibrary.isVideo(f) ? '🎬' : '🖼️'} $f')])
            else
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No videos, GIFs or pictures yet. Upload one:', style: TextStyle(color: LD.muted)),
              ),
            Wrap(spacing: 4, children: [
              _btn('Upload video / GIF / picture', Icons.upload_rounded, () async {
                final names = await Uploads.media();
                if (names.isNotEmpty) {
                  _touch(() => c.text = names.first);
                  _snack('Added ${names.length} file${names.length == 1 ? '' : 's'} to My Media');
                }
              }),
              _btn('Open My Media folder', Icons.folder_open_rounded, () async => openFolder(await MediaLibrary.folder())),
            ]),
          ]);
        },
      );

  List<Widget> fieldsFor(StepDraft d) {
    final rules = [for (final r in st.engine.rules) if (r.id != widget.rule?.id) (r.id, r.name)];
    return switch (d.type) {
      ActionType.playSound => [_soundPicker(d.target)],
      ActionType.speak => [_f(d, d.text, 'What to say', lines: 3)],
      ActionType.overlayAlert => [
          _f(d, d.text, 'Alert text', lines: 2),
          _mediaPicker(d.target, label: 'Your picture / GIF / video (optional)', optional: true),
          const Padding(padding: EdgeInsets.only(top: 8), child: Text('Sound with it (optional)', style: TextStyle(color: LD.muted))),
          _soundPicker(d.extra, optional: true),
          _f(d, d.amount, 'Show it for (seconds)', number: true),
        ],
      ActionType.mediaAlert => [
          _mediaPicker(d.target, label: 'Video / GIF / picture'),
          _f(d, d.text, 'Caption under it (optional)'),
          Row(children: [
            Expanded(child: _f(d, d.amount, 'Seconds (pictures / GIFs)', number: true)),
            const SizedBox(width: 8),
            Expanded(child: _pick(d.extra, 'My Actions screen', [for (var n = 1; n <= 8; n++) ('$n', 'Screen $n')])),
          ]),
        ],
      ActionType.showAlert || ActionType.log => [_f(d, d.text, 'Message')],
      ActionType.wait => [_f(d, d.secs, 'Seconds to wait', number: true, hint: 'e.g. 2 or 0.5')],
      ActionType.obsScene => [
          _f(d, d.target, 'Scene name (exactly as in OBS)'),
          _btn('Pick from OBS', Icons.download_rounded, () => _obsList(d.target, st.obs.scenes, 'OBS scenes')),
        ],
      ActionType.obsSource => [
          _segment(d.amount, const [('1', 'Show'), ('0', 'Hide'), ('2', 'Toggle')]),
          _f(d, d.target, 'Source name (exactly as in OBS)'),
          _f(d, d.extra, 'In scene (empty = the scene on air)'),
          _btn('Pick a source from OBS', Icons.download_rounded, () async {
            final scene = d.extra.text.trim();
            await _obsList(d.target, () async => st.obs.sources(scene.isEmpty ? await st.obs.currentScene() : scene), 'OBS sources');
          }),
        ],
      ActionType.obsText => [
          _f(d, d.target, 'Text source name (as in OBS)'),
          _btn('Pick a source from OBS', Icons.download_rounded,
              () => _obsList(d.target, () async => st.obs.sources(await st.obs.currentScene()), 'OBS sources')),
          _f(d, d.text, 'New text', hint: 'e.g. Last gift: {nickname}'),
        ],
      ActionType.obsFilter => [
          _segment(d.amount, const [('1', 'Turn on'), ('0', 'Turn off'), ('2', 'Toggle')]),
          _f(d, d.target, 'Source (or scene) the filter is on'),
          _f(d, d.extra, 'Filter name'),
          _btn('Pick a filter from OBS', Icons.download_rounded, () => _obsList(d.extra, () => st.obs.filters(d.target.text.trim()), 'Filters')),
        ],
      ActionType.obsMute => [
          _segment(d.amount, const [('1', 'Mute'), ('0', 'Unmute'), ('2', 'Toggle')]),
          _f(d, d.target, 'Audio source (e.g. Mic/Aux)'),
          _btn('Pick from OBS', Icons.download_rounded, () => _obsList(d.target, st.obs.inputs, 'Audio sources')),
        ],
      ActionType.obsOutput => [
          _segment(d.target, const [('record', 'Recording'), ('stream', 'Streaming'), ('replay', 'Save replay'), ('virtualcam', 'Virtual camera')]),
          if (d.target.text != 'replay') _segment(d.amount, const [('1', 'Start'), ('0', 'Stop'), ('2', 'Toggle')]),
        ],
      ActionType.sendChat => [
          _f(d, d.text, 'Message', lines: 2),
          _pick(d.target, 'Send on', [
            ('', 'Same platform as the viewer'),
            ('all', 'Every platform I can send on'),
            for (final p in PlatformId.values) if (p != PlatformId.tiktok) (p.name, p.label),
          ]),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('TikTok doesn\'t let apps send chat, so TikTok replies are spoken or shown on screen instead.',
                style: TextStyle(color: LD.muted, fontSize: 12)),
          ),
        ],
      ActionType.addPoints => [_f(d, d.amount, 'Points (minus to take away)', number: true)],
      ActionType.moderate => [
          _segment(d.target, const [('timeout', 'Time out'), ('ban', 'Ban'), ('delete', 'Delete message')]),
          if (d.target.text == 'timeout') _f(d, d.amount, 'For how many seconds', number: true),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Acts on the viewer who set this off (never on you). Needs you signed in on that platform.',
                style: TextStyle(color: LD.muted, fontSize: 12)),
          ),
        ],
      ActionType.spinWheel => [_pick(d.target, 'Wheel', [for (final w in st.wheels) (w.id, w.name)])],
      ActionType.counter => [
          _f(d, d.target, 'Counter name', hint: 'e.g. deaths, lions'),
          _segment(d.extra, const [('', 'Add'), ('set', 'Set to'), ('reset', 'Reset to 0')]),
          if (d.extra.text != 'reset') _f(d, d.amount, d.extra.text == 'set' ? 'Value' : 'Amount (minus to take away)', number: true),
          Text('Show it anywhere with {counter:${d.target.text.trim().isEmpty ? 'name' : d.target.text.trim()}}. Saved between streams.',
              style: const TextStyle(color: LD.muted, fontSize: 12)),
        ],
      ActionType.setVariable => [
          _f(d, d.target, 'Variable name', hint: 'e.g. lastLion'),
          _segment(d.extra, const [('', 'Set to'), ('add', 'Add a number')]),
          _f(d, d.text, d.extra.text == 'add' ? 'Number to add' : 'Value', hint: '{nickname}'),
          Text('Use it with {var:${d.target.text.trim().isEmpty ? 'name' : d.target.text.trim()}}. Saved between streams.',
              style: const TextStyle(color: LD.muted, fontSize: 12)),
        ],
      ActionType.goalAdd => [
          _pick(d.target, 'Goal', [for (final g in st.goals) (g.id, '${g.title} (${g.metric.label})')]),
          _f(d, d.amount, 'Add (minus to take away)', number: true),
        ],
      ActionType.subathonAdd => [_f(d, d.amount, 'Seconds to add (minus to take away)', number: true)],
      ActionType.runAction => [_pick(d.target, 'Action to run', rules)],
      ActionType.toggleAction => [
          _segment(d.amount, const [('1', 'Turn on'), ('0', 'Turn off'), ('2', 'Switch')]),
          _pick(d.target, 'Which action', rules),
        ],
      ActionType.vtubeHotkey => [
          _f(d, d.target, 'Hotkey name (as in VTube Studio)'),
          _btn('Pick from VTube Studio', Icons.download_rounded, () => _obsList(d.target, st.vtube.hotkeys, 'VTube Studio hotkeys')),
        ],
      ActionType.poll => [
          _f(d, d.text, 'Question | answer 1 | answer 2', hint: 'Best snack? | Pizza | Tacos'),
          _f(d, d.amount, 'Seconds the poll runs', number: true),
        ],
      ActionType.streamTitle => [
          _f(d, d.text, 'New title'),
          _pick(d.target, 'On', const [('', 'Every platform I\'m signed in to'), ('twitch', 'Twitch'), ('kick', 'Kick')]),
        ],
      ActionType.webhook => [_f(d, d.target, 'URL'), _f(d, d.text, 'Note (optional)')],
      ActionType.pressKeys => [
          _f(d, d.text, 'Keys', hint: 'ctrl+shift+f1   (several: ctrl+c, ctrl+v)'),
          const Text('Leafious presses these keys for you — great for game or app hotkeys.', style: TextStyle(color: LD.muted, fontSize: 12)),
        ],
      ActionType.openUrl => [
          _f(d, d.text, 'Website or program', hint: 'https://… or C:\\Games\\game.exe'),
          _btn('Choose a program…', Icons.folder_open_rounded, () async {
            final r = await FilePicker.platform.pickFiles(dialogTitle: 'Choose a program', type: FileType.custom, allowedExtensions: const ['exe', 'bat', 'lnk']);
            final p = r?.files.single.path;
            if (p != null) _touch(() => d.text.text = p);
          }),
        ],
      ActionType.writeFile => [
          _f(d, d.target, 'File name', hint: 'last-gifter.txt'),
          _segment(d.extra, const [('', 'Replace what\'s in it'), ('append', 'Add a new line')]),
          _f(d, d.text, 'Text', hint: '{nickname} sent {gift}'),
          _btn('Open the text files folder', Icons.folder_open_rounded, () async => openFolder(await AppState.textFolder())),
          const Text('Point an OBS "Text (GDI+)" source at this file to show it on stream.', style: TextStyle(color: LD.muted, fontSize: 12)),
        ],
      ActionType.ifElse => _ifFields(d),
      ActionType.randomPick => [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Each time, ONE of the steps inside runs. Tip: add several 🔊 sounds for a random sound.',
                style: TextStyle(color: LD.muted, fontSize: 12)),
          ),
        ],
      ActionType.repeat => [_f(d, d.amount, 'How many times (up to 50)', number: true)],
      ActionType.stop => [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Nothing after this runs. Handy inside an If.', style: TextStyle(color: LD.muted, fontSize: 12)),
          ),
        ],
    };
  }

  List<Widget> _ifFields(StepDraft d) {
    final c = _checkOf(d.text.text);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DropdownButtonFormField<String>(
          key: ValueKey('chk${d.hashCode}${c.id}'),
          initialValue: c.id,
          isExpanded: true,
          dropdownColor: LD.surface2,
          decoration: const InputDecoration(labelText: 'Check', isDense: true),
          items: [for (final k in _checks) DropdownMenuItem(value: k.id, child: Text(k.label))],
          onChanged: (id) => _touch(() {
            final k = _checks.firstWhere((x) => x.id == id);
            if (k.needsName) {
              d.text.text = '${k.left}${_nameIn(d.text.text).isEmpty ? 'name' : _nameIn(d.text.text)}}';
            } else {
              d.text.text = k.left;
            }
            if (k.yesNo) {
              d.extra.text = '==';
              d.target.text = 'true';
            } else if (k.chance) {
              d.extra.text = '<=';
              d.target.text = '50';
            } else if (k.platform) {
              d.extra.text = '==';
              d.target.text = 'tiktok';
            }
          }),
        ),
      ),
      if (c.needsName)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextFormField(
            key: ValueKey('nm${d.hashCode}'),
            initialValue: _nameIn(d.text.text),
            decoration: InputDecoration(labelText: c.id == 'counter' ? 'Counter name' : 'Variable name', isDense: true),
            onChanged: (v) => setState(() {
              d.text.text = '${c.left}${v.trim()}}';
              _dirty = true;
            }),
          ),
        ),
      if (c.id == 'custom') _f(d, d.text, 'Value to check', hint: 'e.g. {args} or {var:mode}'),
      if (c.yesNo)
        _segment(d.target, const [('true', 'Yes'), ('false', 'No')])
      else if (c.chance)
        _f(d, d.target, 'Chance (%)', number: true, hint: '50')
      else if (c.platform)
        _pick(d.target, 'Platform', [for (final p in PlatformId.values) (p.name, p.label)])
      else ...[
        _pick(d.extra, 'Is', [for (final o in _ops) o]),
        if (d.extra.text != 'empty' && d.extra.text != 'notEmpty') _f(d, d.target, 'Value', hint: '100'),
      ],
    ];
  }
}

// ============================================================ step list
/// A reorderable list of step blocks. Used for the main list and for the
/// insides of If / Random / Repeat blocks.
class _StepList extends StatelessWidget {
  const _StepList({required this.list, required this.depth, required this.builder, required this.emptyText});
  final List<StepDraft> list;
  final int depth;
  final _ActionBuilderPageState builder;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final b = builder;
    final body = list.isEmpty
        ? Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: LD.muted.withValues(alpha: .4)),
            ),
            child: Text(emptyText, style: const TextStyle(color: LD.muted)),
          )
        : ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: list.length,
            onReorder: (from, to) => b._touch(() {
              if (to > from) to--;
              list.insert(to, list.removeAt(from));
            }),
            itemBuilder: (context, i) => _StepBlock(
              key: ObjectKey(list[i]),
              draft: list[i],
              index: i,
              list: list,
              depth: depth,
              builder: b,
            ),
          );
    return DragTarget<ActionType>(
      onAcceptWithDetails: (d) => b._touch(() => list.add(StepDraft.fresh(d.data))),
      builder: (context, cand, _) => Container(
        decoration: cand.isEmpty
            ? null
            : BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: LD.neon, width: 2)),
        child: body,
      ),
    );
  }
}

class _StepBlock extends StatelessWidget {
  const _StepBlock({super.key, required this.draft, required this.index, required this.list, required this.depth, required this.builder});
  final StepDraft draft;
  final int index;
  final List<StepDraft> list;
  final int depth;
  final _ActionBuilderPageState builder;

  @override
  Widget build(BuildContext context) {
    final d = draft, b = builder;
    final color = _groupColor(d.type.group);
    Widget inner(String title, List<StepDraft> kids, String empty) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: _StepList(list: kids, depth: depth + 1, builder: b, emptyText: empty),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final t = await b._pickStep();
                  if (t != null) b._touch(() => kids.add(StepDraft.fresh(t)));
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add a step here'),
              ),
            ),
          ]),
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: LD.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border(left: BorderSide(color: color, width: 4)),
          boxShadow: [BoxShadow(color: color.withValues(alpha: .12), blurRadius: 10)],
        ),
        padding: const EdgeInsets.fromLTRB(6, 4, 4, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: MouseRegion(cursor: SystemMouseCursors.grab, child: Icon(Icons.drag_indicator_rounded, color: LD.muted)),
              ),
            ),
            Text('${index + 1}', style: TextStyle(color: color, fontWeight: FontWeight.w900)),
            const SizedBox(width: 8),
            Text(d.type.emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: () => b.refresh(() => d.open = !d.open),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(describeStep(d, b.st), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            IconButton(
              tooltip: d.open ? 'Close' : 'Edit',
              visualDensity: VisualDensity.compact,
              onPressed: () => b.refresh(() => d.open = !d.open),
              icon: Icon(d.open ? Icons.expand_less_rounded : Icons.edit_rounded, size: 18),
            ),
            IconButton(
              tooltip: 'Duplicate',
              visualDensity: VisualDensity.compact,
              onPressed: () => b._touch(() => list.insert(index + 1, d.copy())),
              icon: const Icon(Icons.copy_rounded, size: 18),
            ),
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              onPressed: () => b._touch(() => list.removeAt(index).dispose()),
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ]),
          if (d.open)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: b.fieldsFor(d)),
            ),
          if (d.type == ActionType.ifElse) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                inner('✅ Then do', d.steps, 'Steps here run when it\'s true.'),
                inner('↩️ Otherwise do', d.elseSteps, 'Steps here run when it\'s not (optional).'),
              ]),
            ),
          ],
          if (d.type == ActionType.randomPick || d.type == ActionType.repeat)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
              child: inner(d.type == ActionType.randomPick ? '🎲 One of these' : '🔁 These steps', d.steps, 'Add steps here.'),
            ),
        ]),
      ),
    );
  }
}
