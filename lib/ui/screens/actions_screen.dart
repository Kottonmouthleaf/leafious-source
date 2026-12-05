import 'dart:io';

import 'package:flutter/material.dart';

import '../../automation/rule.dart';
import '../../features/sound/sound_service.dart';
import '../../state/app_state.dart';
import '../app_scope.dart';
import '../theme.dart';
import 'action_builder.dart';

/// "Actions & Events": when something happens on stream → do things.
class ActionsScreen extends StatelessWidget {
  const ActionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageFrame(
      title: 'Actions',
      emoji: '⚡',
      fab: FloatingActionButton.extended(
        backgroundColor: LD.neon,
        foregroundColor: Colors.black,
        onPressed: () => openRuleEditor(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New action', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      children: [
        const Text('When something happens on your LIVE, Leafious does it for you: sounds, voice, overlay alerts, points and more.',
            style: TextStyle(color: LD.muted)),
        const SectionTitle('Quick add', emoji: '✨'),
        SizedBox(
          height: 118,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final t in Rule.templates())
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: SizedBox(
                  width: 170,
                  child: NeonCard(
                    color: LD.purple,
                    glow: .35,
                    padding: const EdgeInsets.all(12),
                    onTap: () {
                      state.saveRule(t.copy()..enabled = true);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added "${t.name}"')));
                    },
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${t.trigger.type.emoji}  ${t.actions.map((a) => a.type.emoji).join(' ')}', style: const TextStyle(fontSize: 18)),
                      const SizedBox(height: 6),
                      Text(t.name, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w800)),
                      const Spacer(),
                      const Text('+ Add', style: TextStyle(color: LD.lime, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        SectionTitle('Your actions (${state.rules.length})', emoji: '🍀'),
        for (final r in state.rules) ...[
          _RuleCard(rule: r, state: state),
          const SizedBox(height: 10),
        ],
        if (state.rules.isEmpty) const Text('No actions yet. Tap a Quick add card above.', style: TextStyle(color: LD.muted)),
      ],
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({required this.rule, required this.state});
  final Rule rule;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final on = rule.enabled;
    return NeonCard(
      color: on ? LD.neon : LD.muted,
      glow: on ? .35 : 0,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      onTap: () => openRuleEditor(context, rule),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: LD.neon.withValues(alpha: on ? .15 : .05)),
          child: Text(rule.trigger.type.emoji, style: const TextStyle(fontSize: 22)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(rule.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final t in rule.triggers) Pill('${t.type.emoji} ${t.describe()}', color: LD.purple),
              if (rule.audience != Audience.everyone) Pill('🔒 ${rule.audience.label}', color: LD.gold),
              for (final a in rule.actions) Pill('${a.type.emoji} ${_short(a)}', color: LD.neon),
              if (rule.cooldownSeconds > 0) Pill('⏳ ${rule.cooldownSeconds}s', color: LD.muted),
              if (rule.userCooldownSeconds > 0) Pill('👤⏳ ${rule.userCooldownSeconds}s', color: LD.muted),
            ]),
          ]),
        ),
        Column(children: [
          Switch(value: on, onChanged: (v) => state.toggleRule(rule, v)),
          IconButton(
            tooltip: 'Test',
            onPressed: () => state.testRule(rule),
            icon: const Icon(Icons.play_arrow_rounded, color: LD.lime),
          ),
        ]),
      ]),
    );
  }

  static String _short(RuleAction a) => switch (a.type) {
        ActionType.playSound => SoundService.info(a.target).label,
        ActionType.speak => 'TTS',
        ActionType.overlayAlert => 'Overlay',
        ActionType.showAlert => 'Pop-up',
        ActionType.addPoints => '+${a.amount} pts',
        ActionType.counter => 'Counter',
        ActionType.webhook => 'Webhook',
        ActionType.log => 'Log',
        ActionType.mediaAlert => 'Media',
        ActionType.wait => 'Wait ${(a.amount / 1000).toStringAsFixed(1)}s',
        ActionType.obsScene => 'OBS scene',
        ActionType.obsSource => 'OBS source',
        ActionType.sendChat => 'Chat',
        ActionType.spinWheel => 'Wheel',
        ActionType.setVariable => 'Variable',
        ActionType.goalAdd => 'Goal +${a.amount}',
        ActionType.subathonAdd => '+${a.amount}s',
        ActionType.runAction => 'Run action',
        ActionType.vtubeHotkey => 'VTube',
        ActionType.poll => 'Poll',
        ActionType.streamTitle => 'Title',
        ActionType.ifElse => 'If',
        ActionType.randomPick => 'Random',
        ActionType.repeat => 'Repeat ×${a.amount}',
        ActionType.stop => 'Stop',
        ActionType.toggleAction => 'On/off',
        ActionType.obsText => 'OBS text',
        ActionType.obsFilter => 'OBS filter',
        ActionType.obsMute => 'OBS mute',
        ActionType.obsOutput => 'OBS ${a.target}',
        ActionType.moderate => a.target.isEmpty ? 'Timeout' : a.target,
        ActionType.pressKeys => 'Keys',
        ActionType.openUrl => 'Open',
        ActionType.writeFile => 'File',
      };
}

void openRuleEditor(BuildContext context, Rule? rule) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => ActionBuilderPage(rule: rule, state: AppScope.read(context)),
  ));
}

/// Opens a folder in Explorer (Windows) / Finder (macOS).
void openFolder(String path) {
  if (Platform.isWindows) {
    Process.run('explorer', [path]);
  } else if (Platform.isMacOS) {
    Process.run('open', [path]);
  }
}
