import 'package:flutter/material.dart';

import '../../core/live_event.dart';
import '../../features/community.dart';
import '../app_scope.dart';
import '../theme.dart';

class ViewersScreen extends StatefulWidget {
  const ViewersScreen({super.key});
  @override
  State<ViewersScreen> createState() => _ViewersScreenState();
}

class _ViewersScreenState extends State<ViewersScreen> {
  String _by = 'points';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.viewers.top(by: _by);
    final p = state.viewers.settings;
    const medals = ['🥇', '🥈', '🥉'];

    Widget field(String label, int value, ValueChanged<int> set) => Expanded(
          child: TextFormField(
            initialValue: '$value',
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: label, isDense: true),
            onChanged: (v) {
              set(int.tryParse(v) ?? value);
              state.savePoints();
            },
          ),
        );

    return PageFrame(
      title: 'Viewers & points',
      emoji: '🏆',
      children: [
        const Text('Every viewer earns 🍀 points for chatting, liking, gifting, following and sharing - '
            'kept between streams. Use {points} in actions, e.g. the !points command.',
            style: TextStyle(color: LD.muted)),
        const SectionTitle('Points rules', emoji: '🍀'),
        NeonCard(
          glow: .3,
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Points enabled', style: TextStyle(fontWeight: FontWeight.w800)),
              value: p.enabled,
              onChanged: (v) {
                p.enabled = v;
                state.savePoints();
              },
            ),
            Row(children: [
              field('Per chat (1/min)', p.perChat, (v) => p.perChat = v),
              const SizedBox(width: 8),
              field('Per 100 likes', p.per100Likes, (v) => p.per100Likes = v),
              const SizedBox(width: 8),
              field('Per coin', p.perCoin, (v) => p.perCoin = v),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              field('Per follow', p.perFollow, (v) => p.perFollow = v),
              const SizedBox(width: 8),
              field('Per share', p.perShare, (v) => p.perShare = v),
              const Spacer(),
            ]),
          ]),
        ),
        SectionTitle('Leaderboard (${state.viewers.byId.length} viewers)', emoji: '📈'),
        Wrap(spacing: 8, children: [
          for (final b in const [('points', '🍀 Points'), ('coins', '🪙 Coins'), ('likes', '❤️ Likes'), ('chats', '💬 Chats')])
            ChoiceChip(label: Text(b.$2), selected: _by == b.$1, onSelected: (_) => setState(() => _by = b.$1)),
        ]),
        const SizedBox(height: 10),
        if (list.isEmpty) const Text('Viewers appear here once you go live.', style: TextStyle(color: LD.muted)),
        for (var i = 0; i < list.length; i++)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: LD.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: (i < 3 ? LD.gold : LD.neon).withValues(alpha: i < 3 ? .6 : .15)),
            ),
            child: Row(children: [
              SizedBox(width: 40, child: Text(i < 3 ? medals[i] : '#${i + 1}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
              Avatar(url: list[i].avatarUrl, size: 36, ring: i < 3 ? LD.gold : LD.neon),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(list[i].displayName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('${ViewerBook.platformOf(list[i].id).emoji} ${ViewerBook.platformOf(list[i].id).label} · @${list[i].username}',
                      style: const TextStyle(color: LD.muted, fontSize: 12)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('🍀 ${list[i].points}', style: const TextStyle(color: LD.neon, fontWeight: FontWeight.w900)),
                Text('🪙 ${list[i].coins}  ❤️ ${list[i].likes}  💬 ${list[i].chats}', style: const TextStyle(color: LD.muted, fontSize: 11)),
              ]),
            ]),
          ),
      ],
    );
  }
}
