import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../ui/app_scope.dart';
import '../ui/screens/viewers_screen.dart';
import '../ui/theme.dart';
import 'mobile_controller.dart';

/// Mobile mode: the stats, top gifters, recap and thank-you list live here,
/// so the Live tab stays simple while streaming.
class AfterStreamScreen extends StatelessWidget {
  const AfterStreamScreen({super.key});

  static String thankYouList(SessionStats s) {
    final out = <String>['💚 Thank you for an amazing live!'];
    final gifters = s.leaderboard;
    if (gifters.isNotEmpty) {
      out.add('');
      out.add('🎁 Gifters:');
      for (final g in gifters.take(25)) {
        out.add('  ${g.name} (${g.coins} coins)');
      }
      if (gifters.length > 25) out.add('  + ${gifters.length - 25} more');
    }
    if (s.followerNames.isNotEmpty) {
      out.add('');
      out.add('➕ New followers: ${s.followerNames.take(40).join(', ')}${s.followerNames.length > 40 ? ' + ${s.followerNames.length - 40} more' : ''}');
    }
    final loud = s.chatters.values.toList()..sort((a, b) => b.count.compareTo(a.count));
    if (loud.isNotEmpty) {
      out.add('');
      out.add('💬 Most active in chat: ${loud.take(5).map((c) => c.name).join(', ')}');
    }
    return out.join('\n');
  }

  void _copy(BuildContext context, String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what copied - paste it in your story, Discord or a post')));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.stats;
    final mins = DateTime.now().difference(s.liveSince ?? s.started).inMinutes;
    final dur = mins >= 60 ? '${mins ~/ 60}h ${mins % 60}m' : '${mins}m';
    final board = s.leaderboard;
    const medals = ['🥇', '🥈', '🥉'];

    return PageFrame(
      title: 'After stream',
      emoji: '📈',
      children: [
        Text(state.isLive ? 'You are live - these numbers keep updating.' : 'Your last stream at a glance.',
            style: const TextStyle(color: LD.muted)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.3,
          children: [
            StatTile(emoji: '⏱️', label: 'Length', value: dur, color: LD.cyan),
            StatTile(emoji: '👀', label: 'Most watching', value: '${s.peakViewers}', color: LD.cyan),
            StatTile(emoji: '❤️', label: 'Likes', value: MobileController.compact(s.totalLikes), color: LD.pink),
            StatTile(emoji: '🪙', label: 'Coins', value: MobileController.compact(s.coins), color: LD.gold),
            StatTile(emoji: '🎁', label: 'Gifts', value: '${s.gifts}', color: LD.gold),
            StatTile(emoji: '➕', label: 'New follows', value: '${s.follows}', color: LD.neon),
            StatTile(emoji: '🔁', label: 'Shares', value: '${s.shares}', color: LD.purple),
            StatTile(emoji: '💬', label: 'Chats', value: '${s.chats} from ${s.chatters.length}', color: LD.lime),
          ],
        ),
        const SectionTitle('Top gifters', emoji: '🏆'),
        if (s.topGift != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NeonCard(
              color: LD.gold,
              glow: .4,
              child: Row(children: [
                Avatar(url: s.topGift!.avatar, size: 44, ring: LD.gold),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Biggest gift', style: TextStyle(color: LD.muted, fontSize: 12)),
                    Text(s.topGift!.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                    Text('${s.topGift!.gift} · ${s.topGift!.coins} coins', style: const TextStyle(color: LD.gold)),
                  ]),
                ),
              ]),
            ),
          ),
        if (board.isEmpty)
          const Text('No gifts yet.', style: TextStyle(color: LD.muted))
        else
          NeonCard(
            color: LD.gold,
            glow: .2,
            child: Column(children: [
              for (var i = 0; i < board.length && i < 10; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Avatar(url: board[i].avatar, size: 36),
                  title: Text('${i < 3 ? medals[i] : '${i + 1}.'} ${board[i].name}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: Text('🪙 ${board[i].coins}', style: const TextStyle(color: LD.gold, fontWeight: FontWeight.w800)),
                ),
            ]),
          ),
        const SectionTitle('Share & thank', emoji: '💚'),
        NeonCard(
          color: LD.neon,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Copy a ready-made recap or thank-you list and paste it anywhere.', style: TextStyle(color: LD.muted)),
            const SizedBox(height: 10),
            NeonButton(
              label: 'Copy stream recap',
              icon: Icons.copy_rounded,
              onPressed: () => _copy(context, state.buildRecap(discord: false), 'Recap'),
            ),
            const SizedBox(height: 8),
            NeonButton(
              label: 'Copy thank-you list',
              icon: Icons.favorite_rounded,
              gradient: LD.purpleGradient,
              foreground: Colors.white,
              onPressed: () => _copy(context, thankYouList(s), 'Thank-you list'),
            ),
          ]),
        ),
        const SectionTitle('Viewers & points', emoji: '🍀'),
        NeonCard(
          color: LD.purple,
          glow: .2,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ViewersScreen())),
          child: const Row(children: [
            Expanded(child: Text('Leaderboard, loyalty points and everyone who showed up')),
            Icon(Icons.chevron_right_rounded),
          ]),
        ),
        const SizedBox(height: 16),
        if (!state.anyActive)
          OutlinedButton.icon(
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Start fresh for the next stream'),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear these numbers?'),
                  content: const Text('Copy your recap first if you want to keep it. Viewers and points are kept.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
                  ],
                ),
              );
              if (ok == true) state.newSession();
            },
          ),
      ],
    );
  }
}
