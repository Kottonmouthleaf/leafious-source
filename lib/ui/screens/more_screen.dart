import 'package:flutter/material.dart';

import '../theme.dart';
import 'docks_screen.dart';
import 'studio_screen.dart';
import 'giveaway_screen.dart';
import 'goals_screen.dart';
import 'settings_screen.dart';
import 'sounds_tts_screen.dart';
import 'viewers_screen.dart';

/// Phone-only hub for everything that doesn't fit in the bottom bar.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      ('🎡', 'Studio', 'Wheels, subathon, games, media, quotes', LD.purple, const StudioScreen()),
      ('🧩', 'Docks', 'Chat & panels inside OBS and more', LD.lime, const DocksScreen()),
      ('🔊', 'Sounds & TTS', 'Voice, read chat, alert sounds', LD.cyan, const SoundsTtsScreen()),
      ('🎯', 'Goals', 'Like, follower & coin goals', LD.purple, const GoalsScreen()),
      ('🏆', 'Viewers & points', 'Leaderboard and loyalty points', LD.gold, const ViewersScreen()),
      ('🎁', 'Giveaway', 'Keyword entry and random draw', LD.pink, const GiveawayScreen()),
      ('⚙️', 'Settings', 'Account, connection, moderation', LD.neon, const SettingsScreen()),
    ];
    return PageFrame(
      title: 'More',
      emoji: '🍀',
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.05,
          children: [
            for (final i in items)
              NeonCard(
                color: i.$4,
                glow: .45,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => i.$5)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(i.$1, style: const TextStyle(fontSize: 34)),
                  const Spacer(),
                  Text(i.$2, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: i.$4)),
                  const SizedBox(height: 2),
                  Text(i.$3, style: const TextStyle(color: LD.muted, fontSize: 12)),
                ]),
              ),
          ],
        ),
      ],
    );
  }
}
