import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme.dart';

class GiveawayScreen extends StatefulWidget {
  const GiveawayScreen({super.key});
  @override
  State<GiveawayScreen> createState() => _GiveawayScreenState();
}

class _GiveawayScreenState extends State<GiveawayScreen> {
  TextEditingController? _kw;

  @override
  void dispose() {
    _kw?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final g = state.giveaway;
    _kw ??= TextEditingController(text: g.keyword);
    final winner = g.winner;

    return PageFrame(
      title: 'Giveaway',
      emoji: '🎁',
      children: [
        NeonCard(
          gradient: LD.heroGradient,
          glow: .8,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Pill(g.open ? '● OPEN' : '○ CLOSED', color: g.open ? LD.neon : LD.muted),
              const Spacer(),
              Text('${g.entries.length}', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: LD.lime)),
              const SizedBox(width: 6),
              const Text('entries', style: TextStyle(color: LD.muted)),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _kw,
              enabled: !g.open,
              decoration: const InputDecoration(labelText: 'Viewers type this to enter'),
              onChanged: (v) => g.keyword = v.trim(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Followers only'),
              value: g.followersOnly,
              onChanged: g.open ? null : (v) => setState(() => g.followersOnly = v),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: [
              NeonButton(
                label: g.open ? 'Close entries' : 'Open giveaway',
                icon: g.open ? Icons.lock_rounded : Icons.lock_open_rounded,
                gradient: g.open ? LD.purpleGradient : LD.neonGradient,
                foreground: g.open ? Colors.white : Colors.black,
                onPressed: () => state.giveawayOpen(!g.open),
              ),
              NeonButton(
                label: 'Draw winner',
                icon: Icons.casino_rounded,
                gradient: const LinearGradient(colors: [LD.gold, Color(0xFFFFA23B)]),
                onPressed: g.entries.isEmpty ? null : state.giveawayDraw,
              ),
            ]),
          ]),
        ),
        if (winner != null) ...[
          const SizedBox(height: 14),
          NeonCard(
            color: LD.gold,
            glow: 1,
            child: Row(children: [
              Avatar(url: winner.avatarUrl, size: 56, ring: LD.gold),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('🏆 WINNER', style: TextStyle(color: LD.gold, fontWeight: FontWeight.w900, letterSpacing: 2)),
                  Text(winner.displayName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  Text('@${winner.username}', style: const TextStyle(color: LD.muted)),
                ]),
              ),
            ]),
          ),
        ],
        const SectionTitle('Entries', emoji: '🙋'),
        if (g.entries.isEmpty) const Text('Open the giveaway and ask chat to type the keyword.', style: TextStyle(color: LD.muted)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final u in g.entries.values)
            Chip(avatar: Avatar(url: u.avatarUrl, size: 24), label: Text(u.displayName)),
        ]),
      ],
    );
  }
}
