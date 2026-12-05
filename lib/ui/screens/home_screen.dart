import 'package:flutter/material.dart';

import '../../features/community.dart';
import '../../state/app_state.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/go_live_card.dart';
import '../widgets/platforms_card.dart';
import '../widgets/simulate_menu.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.stats;
    final wide = MediaQuery.sizeOf(context).width >= 700;

    return PageFrame(
      title: 'Leafious',
      actions: const [SimulateMenu()],
      children: [
        const GoLiveCard(),
        const SizedBox(height: 12),
        const AudienceCard(),
        const SectionTitle('Stream stats', emoji: '📊'),
        GridView.count(
          crossAxisCount: wide ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: wide ? 2.4 : 2.0,
          children: [
            StatTile(emoji: '👀', label: 'Viewers', value: _n(s.viewers), color: LD.cyan),
            StatTile(emoji: '❤️', label: 'Likes', value: _n(s.totalLikes), color: LD.pink),
            StatTile(emoji: '🪙', label: 'Coins', value: _n(s.coins), color: LD.gold),
            StatTile(emoji: '➕', label: 'New follows', value: _n(s.follows), color: LD.neon),
            StatTile(emoji: '🎁', label: 'Gifts', value: _n(s.gifts), color: LD.purple),
            StatTile(emoji: '🔁', label: 'Shares', value: _n(s.shares), color: LD.lime),
            StatTile(emoji: '💬', label: 'Chats', value: _n(s.chats), color: LD.cyan),
            StatTile(emoji: '🚩', label: 'Flagged', value: _n(s.flagged), color: LD.red),
          ],
        ),
        const SectionTitle('Goals', emoji: '🎯'),
        NeonCard(
          color: LD.purple,
          child: Column(children: [
            for (final g in state.goals) ...[
              _GoalBar(title: '${g.metric.emoji} ${g.title}', current: state.goalCurrent(g), target: g.target),
              const SizedBox(height: 10),
            ],
            if (state.goals.isEmpty) const Text('No goals yet - add some in Goals.', style: TextStyle(color: LD.muted)),
          ]),
        ),
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _topGifters(state)),
            const SizedBox(width: 12),
            Expanded(child: _activity(state)),
          ])
        else ...[
          _topGifters(state),
          _activity(state),
        ],
      ],
    );
  }

  Widget _topGifters(AppState state) {
    final list = state.stats.leaderboard;
    const medals = ['🥇', '🥈', '🥉'];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Top gifters', emoji: '🏆'),
      NeonCard(
        color: LD.gold,
        glow: .3,
        child: list.isEmpty
            ? const Text('Gifts will show up here while you are live.', style: TextStyle(color: LD.muted))
            : Column(children: [
                for (var i = 0; i < list.length && i < 5; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      SizedBox(width: 34, child: Text(i < 3 ? medals[i] : '#${i + 1}', style: const TextStyle(fontSize: 20))),
                      Avatar(url: list[i].avatar, size: 30, ring: LD.gold),
                      const SizedBox(width: 10),
                      Expanded(child: Text(list[i].name, overflow: TextOverflow.ellipsis)),
                      Text('🪙 ${_n(list[i].coins)}', style: const TextStyle(color: LD.gold, fontWeight: FontWeight.w800)),
                    ]),
                  ),
              ]),
      ),
    ]);
  }

  Widget _activity(AppState state) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('Recent actions', emoji: '⚡'),
        NeonCard(
          glow: .3,
          child: state.activity.isEmpty
              ? const Text('When your actions fire (sounds, TTS, alerts) they show up here.',
                  style: TextStyle(color: LD.muted))
              : Column(children: [
                  for (final a in state.activity.take(8))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Text(a.emoji),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(a.text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: a.isError ? LD.red : LD.text)),
                        ),
                      ]),
                    ),
                ]),
        ),
      ]);

  static String _n(int v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 10000) return '${(v / 1000).toStringAsFixed(1)}K';
    return '$v';
  }
}

class _GoalBar extends StatelessWidget {
  const _GoalBar({required this.title, required this.current, required this.target});
  final String title;
  final int current;
  final int target;
  @override
  Widget build(BuildContext context) {
    final pct = target <= 0 ? 0.0 : (current / target).clamp(0.0, 1.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
        Text('$current / $target', style: const TextStyle(color: LD.lime, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(children: [
          Container(height: 14, color: LD.bg2),
          FractionallySizedBox(
            widthFactor: pct,
            child: Container(
              height: 14,
              decoration: BoxDecoration(gradient: LD.neonGradient, boxShadow: LD.glow(LD.neon, .6)),
            ),
          ),
        ]),
      ),
    ]);
  }
}
