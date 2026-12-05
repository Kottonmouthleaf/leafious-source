import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../features/community.dart';
import '../app_scope.dart';
import '../theme.dart';

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageFrame(
      title: 'Goals',
      emoji: '🎯',
      fab: FloatingActionButton.extended(
        backgroundColor: LD.neon,
        foregroundColor: Colors.black,
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New goal', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      children: [
        Text(AppMode.isMobile ? 'Leafious tells you out loud at halfway, almost there, and when a goal is reached.' : 'Goal bars update live and show on your stream with the "Goal bars" overlay.',
            style: TextStyle(color: LD.muted)),
        const SizedBox(height: 12),
        for (final g in state.goals) ...[
          NeonCard(
            color: LD.purple,
            glow: .35,
            onTap: () => _edit(context, g),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(g.metric.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(child: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                Text('${state.goalCurrent(g)} / ${g.target}', style: const TextStyle(color: LD.lime, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: g.target <= 0 ? 0 : (state.goalCurrent(g) / g.target).clamp(0.0, 1.0),
                  minHeight: 16,
                  backgroundColor: LD.bg2,
                  color: LD.neon,
                ),
              ),
            ]),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  void _edit(BuildContext context, Goal? goal) {
    final state = AppScope.read(context);
    final title = TextEditingController(text: goal?.title ?? 'New goal');
    final target = TextEditingController(text: '${goal?.target ?? 100}');
    var metric = goal?.metric ?? GoalMetric.likes;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: LD.surface,
          title: Text(goal == null ? 'New goal' : 'Edit goal'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in GoalMetric.values)
                ChoiceChip(label: Text('${m.emoji} ${m.label}'), selected: metric == m, onSelected: (_) => set(() => metric = m)),
            ]),
            const SizedBox(height: 10),
            TextField(controller: target, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target')),
          ]),
          actions: [
            if (goal != null)
              TextButton(
                onPressed: () {
                  state.goals.removeWhere((g) => g.id == goal.id);
                  state.saveGoals();
                  Navigator.pop(ctx);
                },
                child: const Text('Delete', style: TextStyle(color: LD.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final t = int.tryParse(target.text) ?? 100;
                if (goal == null) {
                  state.goals.add(Goal(title: title.text.trim(), metric: metric, target: t));
                } else {
                  goal
                    ..title = title.text.trim()
                    ..metric = metric
                    ..target = t;
                }
                state.saveGoals();
                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
