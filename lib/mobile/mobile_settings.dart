import 'package:flutter/material.dart';

import '../core/live_event.dart';
import '../ui/app_scope.dart';
import '../ui/screens/goals_screen.dart';
import '../ui/screens/sounds_tts_screen.dart';
import '../ui/theme.dart';

/// Settings → Mobile mode (phones only).
class MobileSettingsCard extends StatefulWidget {
  const MobileSettingsCard({super.key});
  @override
  State<MobileSettingsCard> createState() => _MobileSettingsCardState();
}

class _MobileSettingsCardState extends State<MobileSettingsCard> {
  Widget _switch(String title, String sub, bool value, ValueChanged<bool> set) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(sub, style: const TextStyle(color: LD.muted, fontSize: 12.5)),
        value: value,
        onChanged: (v) => setState(() => set(v)),
      );

  Widget _link(IconData icon, String title, String sub, Widget page) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: LD.neon),
        title: Text(title),
        subtitle: Text(sub, style: const TextStyle(color: LD.muted, fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
      );

  Widget _numberRow(String label, int value, List<int> options, String Function(int) show, ValueChanged<int> set) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label)),
          DropdownButton<int>(
            value: options.contains(value) ? value : options.first,
            items: [for (final o in options) DropdownMenuItem(value: o, child: Text(show(o)))],
            onChanged: (v) => setState(() => set(v ?? value)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = state.mobile!;
    final p = m.prefs;
    final sa = state.subathon;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Mobile mode', emoji: '📱'),
      NeonCard(
        color: LD.neon,
        glow: .3,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _switch('Connect when Leafious opens', 'Goes live with ${p.platform.label} by itself', p.autoConnect, (v) => p.autoConnect = v),
          _switch('Only talk in my earbuds', m.headphones ? '🎧 Earbuds connected right now' : 'Stays quiet unless earbuds or headphones are connected',
              p.earbudsOnly, (v) => p.earbudsOnly = v),
          _switch('Smart voice line', 'Big gifts first, skips repeated spam and reads names without emoji', p.smartVoice, (v) => p.smartVoice = v),
          _switch('Vibrate for big moments', 'Big gifts, goals reached and subathon warnings', p.vibrate, (v) => p.vibrate = v),
          _numberRow('A "big gift" is', p.bigGift, const [50, 100, 500, 1000, 5000], (o) => '$o+ coins', (v) => p.bigGift = v),
          _switch('Say hi to first-time chatters', '"Welcome in, name!"', p.welcome, (v) => p.welcome = v),
          _switch('Subathon & goal callouts', 'Time added, time left, halfway, almost there, goal reached', p.callouts, (v) => p.callouts = v),
          _numberRow('Stats check-in', p.checkInMinutes, const [0, 10, 15, 30, 60], (o) => o == 0 ? 'Off' : 'Every $o min',
              (v) => p.checkInMinutes = v),
          _switch('Coach mode', 'Gentle reminders: ask for follows and shares, greet chat, drink water', p.coach, (v) => p.coach = v),
          if (p.coach)
            _switch('Coach only in earbuds', 'So viewers never hear the reminders', p.coachEarbudsOnly, (v) => p.coachEarbudsOnly = v),
          _switch('Battery saver', 'Updates the lock-screen card less often and skips reading chat (alerts still talk)', p.batterySaver,
              (v) => p.batterySaver = v),
        ]),
      ),
      const SectionTitle('Subathon time', emoji: '⏳'),
      NeonCard(
        color: LD.gold,
        glow: .25,
        child: Column(children: [
          _numberRow('Each coin adds', sa.perCoin, const [0, 1, 2, 3, 5, 6, 10, 15, 30, 60], (o) => o == 0 ? 'Nothing' : '$o sec',
              (v) => setState(() {
                    sa.perCoin = v;
                    state.saveSubathon();
                  })),
          _numberRow('Each follow adds', sa.perFollow, const [0, 10, 15, 30, 60, 120], (o) => o == 0 ? 'Nothing' : '$o sec',
              (v) => setState(() {
                    sa.perFollow = v;
                    state.saveSubathon();
                  })),
          _numberRow('Each sub adds', sa.perSub, const [0, 60, 120, 300, 600], (o) => o == 0 ? 'Nothing' : '${o ~/ 60} min',
              (v) => setState(() {
                    sa.perSub = v;
                    state.saveSubathon();
                  })),
          _numberRow('Each share adds', sa.perShare, const [0, 5, 10, 30, 60], (o) => o == 0 ? 'Nothing' : '$o sec',
              (v) => setState(() {
                    sa.perShare = v;
                    state.saveSubathon();
                  })),
        ]),
      ),
      const SectionTitle('Voice, sounds & goals', emoji: '🗣️'),
      NeonCard(
        color: LD.purple,
        glow: .25,
        child: Column(children: [
          _link(Icons.record_voice_over_rounded, 'Voice & sounds', 'Pick the voice, speed and volume, read chat', const SoundsTtsScreen()),
          _link(Icons.flag_rounded, 'Goals', 'Like, follower and coin goals that are called out loud', const GoalsScreen()),
        ]),
      ),
    ]);
  }
}
