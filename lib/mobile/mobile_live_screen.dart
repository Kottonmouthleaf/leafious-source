import 'dart:async';

import 'package:flutter/material.dart';

import '../automation/test_events.dart';
import '../core/live_event.dart';
import '../core/platform_connector.dart';
import '../features/community.dart';
import '../ui/app_scope.dart';
import '../ui/screens/goals_screen.dart';
import '../ui/screens/live_screen.dart' show platformColor;
import '../ui/screens/settings_screen.dart';
import '../ui/theme.dart';
import 'mobile_controller.dart';

/// Mobile mode's main tab: pick a platform, go live, and keep an eye on the
/// numbers. Leafious keeps talking in the background while you're in the
/// TikTok / Twitch / YouTube app.
class MobileLiveScreen extends StatefulWidget {
  const MobileLiveScreen({super.key});
  @override
  State<MobileLiveScreen> createState() => _MobileLiveScreenState();
}

class _MobileLiveScreenState extends State<MobileLiveScreen> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && AppScope.read(context).subathon.running) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = state.mobile!;
    final p = m.prefs;
    final selected = p.platform;
    final status = state.statusOf(selected);
    final active = state.anyActive;
    final live = state.isLive;
    final channel = state.channelLabel(selected);
    final s = state.stats;

    return PageFrame(
      title: 'Live',
      emoji: '🔴',
      children: [
        // ------------------------------------------------ go live card
        NeonCard(
          gradient: LD.heroGradient,
          glow: .9,
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const LeafLogo(size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const GradientText('Leafious', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                  Text(
                    live
                        ? 'Live on ${state.connectedPlatforms.first.label}'
                        : active
                            ? 'Connecting to ${selected.label}…'
                            : 'Stream from your phone',
                    style: TextStyle(color: live ? LD.lime : LD.muted, fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
              Pill(live ? '● LIVE' : '○ OFFLINE', color: live ? LD.neon : LD.muted),
            ]),
            const SizedBox(height: 14),
            const Text('Where are you going live?', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final id in PlatformId.values)
                ChoiceChip(
                  label: Text(id.label),
                  selected: id == selected,
                  selectedColor: platformColor(id).withValues(alpha: .35),
                  side: BorderSide(color: platformColor(id).withValues(alpha: .7)),
                  onSelected: active
                      ? null
                      : (_) => setState(() => p.platform = id),
                ),
            ]),
            const SizedBox(height: 12),
            if (channel == null) ...[
              Text('Set up ${selected.label} first (sign in or type your channel name).', style: const TextStyle(color: LD.gold)),
              const SizedBox(height: 10),
              NeonButton(
                label: 'Set up ${selected.label}',
                icon: Icons.link_rounded,
                expand: true,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
              ),
            ] else ...[
              Text('Channel: $channel', style: const TextStyle(color: LD.muted)),
              if (status.phase == ConnectionPhase.error && status.message != null) ...[
                const SizedBox(height: 6),
                Text(status.message!, style: const TextStyle(color: LD.red)),
              ],
              const SizedBox(height: 10),
              active
                  ? NeonButton(
                      label: live ? 'End live' : 'Stop connecting',
                      icon: Icons.stop_rounded,
                      expand: true,
                      big: true,
                      gradient: const LinearGradient(colors: [LD.red, LD.pink]),
                      foreground: Colors.white,
                      onPressed: () => m.endLive(),
                    )
                  : NeonButton(
                      label: 'Go live with Leafious',
                      icon: Icons.play_arrow_rounded,
                      expand: true,
                      big: true,
                      onPressed: () => m.goLive(),
                    ),
            ],
            const SizedBox(height: 10),
            Text(
              'Start your live in the ${selected.label} app, then tap Go live here. Leafious keeps reading alerts and '
              'counting in the background${m.session.running ? ' (see your notification / lock screen)' : ''}.',
              style: const TextStyle(color: LD.muted, fontSize: 12.5),
            ),
          ]),
        ),

        // ------------------------------------------------------ numbers
        const SectionTitle('Right now', emoji: '📊'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.3,
          children: [
            StatTile(emoji: '👀', label: 'Watching', value: '${s.viewers}', color: LD.cyan),
            StatTile(emoji: '❤️', label: 'Likes', value: MobileController.compact(s.totalLikes), color: LD.pink),
            StatTile(emoji: '🪙', label: 'Coins', value: MobileController.compact(s.coins), color: LD.gold),
            StatTile(emoji: '➕', label: 'New follows', value: '${s.follows}', color: LD.neon),
            StatTile(emoji: '🔁', label: 'Shares', value: '${s.shares}', color: LD.purple),
            StatTile(emoji: '💬', label: 'Chats', value: '${s.chats}', color: LD.lime),
          ],
        ),

        // ------------------------------------------------- quick controls
        const SectionTitle('Voice & sounds', emoji: '🗣️'),
        NeonCard(
          color: LD.purple,
          glow: .3,
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Voice & alert sounds on'),
              subtitle: Text(p.voicePaused ? 'Paused - nothing will be said or played' : 'Alerts and actions talk out loud'),
              value: !p.voicePaused,
              onChanged: (v) => m.setVoicePaused(!v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Only talk in my earbuds'),
              subtitle: Text(m.headphones ? '🎧 Earbuds connected' : 'No earbuds found - Leafious stays quiet while this is on'),
              value: p.earbudsOnly,
              onChanged: (v) => setState(() => p.earbudsOnly = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Read chat out loud'),
              subtitle: Text(p.batterySaver ? 'Off while battery saver is on' : 'Uses your chat voice settings'),
              value: state.tts.settings.readChat,
              onChanged: (v) {
                state.tts.settings.readChat = v;
                state.saveTts();
                setState(() {});
              },
            ),
          ]),
        ),

        // ------------------------------------------------------ subathon
        const SectionTitle('Subathon timer', emoji: '⏳'),
        _SubathonCard(onSnack: _snack),

        // --------------------------------------------------------- goals
        SectionTitle('Goals', emoji: '🎯', trailing: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GoalsScreen())),
          child: const Text('Edit'),
        )),
        if (state.goals.isEmpty)
          const Text('No goals yet. Tap Edit to add a like or follower goal - Leafious calls out halfway, almost there and done.',
              style: TextStyle(color: LD.muted)),
        for (final g in state.goals) _GoalRow(goal: g, current: state.goalCurrent(g)),

        // ---------------------------------------------------------- test
        const SectionTitle('Try it', emoji: '🧪'),
        NeonCard(
          color: LD.cyan,
          glow: .2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Send a pretend event to hear your alerts and actions (not shown to viewers).', style: TextStyle(color: LD.muted)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (key, label) in TestEvents.menu)
                ActionChip(
                  label: Text(label.replaceFirst('Test: ', '')),
                  onPressed: () => state.simulate(TestEvents.byKey(key, likesSoFar: state.stats.totalLikes)),
                ),
            ]),
          ]),
        ),
      ],
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.goal, required this.current});
  final Goal goal;
  final int current;

  @override
  Widget build(BuildContext context) {
    final pct = goal.target <= 0 ? 0.0 : (current / goal.target).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: NeonCard(
        color: LD.purple,
        glow: .2,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(goal.metric.emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Expanded(child: Text(goal.title, style: const TextStyle(fontWeight: FontWeight.w800))),
            Text('${MobileController.compact(current)} / ${MobileController.compact(goal.target)}',
                style: const TextStyle(color: LD.lime, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: pct, minHeight: 10, color: LD.neon, backgroundColor: LD.surface2),
          ),
        ]),
      ),
    );
  }
}

class _SubathonCard extends StatelessWidget {
  const _SubathonCard({required this.onSnack});
  final void Function(String) onSnack;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sa = state.subathon;
    final m = state.mobile!;
    void add(int minutes) {
      state.subathonAdd(minutes * 60);
      state.saveSubathon();
    }

    return NeonCard(
      color: LD.gold,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(MobileController.clock(sa.left),
                style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: sa.running ? LD.gold : LD.muted)),
          ),
          NeonButton(
            label: sa.running ? 'Pause' : 'Start',
            icon: sa.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
            onPressed: () {
              sa.running ? sa.pause() : sa.start();
              state.saveSubathon();
            },
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ActionChip(label: const Text('+5 min'), onPressed: () => add(5)),
          ActionChip(label: const Text('+30 min'), onPressed: () => add(30)),
          ActionChip(label: const Text('−5 min'), onPressed: () => add(-5)),
          ActionChip(
            label: const Text('Set time…'),
            onPressed: () async {
              final d = await showModalBottomSheet<Duration>(
                context: context,
                backgroundColor: LD.bg2,
                builder: (ctx) => SafeArea(
                  child: Wrap(children: [
                    for (final mins in const [15, 30, 60, 120, 180, 240, 360])
                      ListTile(
                        title: Text(mins < 60 ? '$mins minutes' : '${mins ~/ 60} hour${mins >= 120 ? 's' : ''}'),
                        onTap: () => Navigator.pop(ctx, Duration(minutes: mins)),
                      ),
                  ]),
                ),
              );
              if (d != null) {
                sa.set(d);
                state.saveSubathon();
              }
            },
          ),
          ActionChip(
            avatar: const Icon(Icons.volume_up_rounded, size: 18),
            label: const Text('Say time left'),
            onPressed: () {
              if (!m.canTalk()) onSnack('Voice is paused or waiting for earbuds');
              m.say('Subathon: ${MobileController.spoken(sa.left)} left.', priority: 2);
            },
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          'Gifts, follows and subs add time automatically (change how much under Settings → Subathon). '
          'Leafious says when time is added and at 60, 30, 10, 5 and 1 minute left.',
          style: const TextStyle(color: LD.muted, fontSize: 12.5),
        ),
      ]),
    );
  }
}
