import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/studio/media_library.dart';
import '../../features/studio/studio_models.dart';
import '../../state/app_state.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../../features/uploads.dart';
import 'actions_screen.dart' show openFolder;

/// Wheel of Actions, subathon timer, viewer games, My Media, quotes & credits.
class StudioScreen extends StatelessWidget {
  const StudioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageFrame(
      title: 'Studio',
      emoji: '🎡',
      children: [
        const Text('Wheels, timers, games and media for your stream. Add the matching overlays from the Overlays page.',
            style: TextStyle(color: LD.muted)),
        const SectionTitle('Wheel of Actions', emoji: '🎡'),
        for (final w in state.wheels) _WheelCard(wheel: w),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              state.wheels.add(Wheel(name: 'Wheel ${state.wheels.length + 1}', segments: Wheel.starter().segments));
              state.saveWheels();
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a wheel'),
          ),
        ),
        const SectionTitle('Subathon timer', emoji: '⏱️'),
        const _SubathonCard(),
        const SectionTitle('Viewer games', emoji: '🎮'),
        NeonCard(
          color: LD.gold,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('🪙 Coin Match', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const Text('A timed auction: viewers bid with gifts, the biggest total wins. Overlay: game/coinmatch.',
                style: TextStyle(color: LD.muted)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final secs in const [60, 120, 300])
                FilledButton(onPressed: () => state.startCoinMatch(secs), child: Text('Start ${secs ~/ 60} min')),
              OutlinedButton(onPressed: state.stopCoinMatch, child: const Text('End now')),
            ]),
            const Divider(height: 26),
            const Text('⚽ Penalty shootout', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const Text('Every gift is a shot on goal; bigger gifts score more often. Overlay: game/penalty.',
                style: TextStyle(color: LD.muted)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: state.resetPenalty, child: const Text('Reset the scoreboard')),
          ]),
        ),
        const SectionTitle('My Media', emoji: '🎬'),
        NeonCard(
          color: LD.cyan,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Drop videos (.mp4, .webm), GIFs and pictures here, then use them in actions with '
                '"Video / GIF / picture on stream". Add the My Actions overlay to OBS or LIVE Studio.',
                style: TextStyle(color: LD.muted, height: 1.4)),
            const SizedBox(height: 10),
            FutureBuilder<List<String>>(
              future: MediaLibrary.list(),
              builder: (context, snap) => Text(
                '${snap.data?.length ?? 0} file(s) in My Media',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              NeonButton(
                label: 'Upload videos / GIFs / pictures',
                icon: Icons.upload_rounded,
                onPressed: () async {
                  final names = await Uploads.media();
                  if (names.isNotEmpty && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Added ${names.length} file${names.length == 1 ? '' : 's'} to My Media')));
                    state.refreshUi();
                  }
                },
              ),
              FilledButton.icon(
                onPressed: () async => openFolder(await MediaLibrary.folder()),
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('Open My Media folder'),
              ),
            ]),
          ]),
        ),
        const SectionTitle('Quotes', emoji: '💬'),
        const _QuotesCard(),
        const SectionTitle('Credits', emoji: '🎬'),
        NeonCard(
          color: LD.purple,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('End-of-stream credits that roll your followers, gifters, subs, raiders and chatters. '
                'Add the "credits" overlay, then press Roll.',
                style: TextStyle(color: LD.muted, height: 1.4)),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: state.rollCredits,
              icon: const Icon(Icons.movie_creation_rounded),
              label: const Text('Roll credits'),
            ),
          ]),
        ),
        if (state.engine.variables.isNotEmpty || state.engine.counters.isNotEmpty) ...[
          const SectionTitle('Variables & counters', emoji: '🧮'),
          NeonCard(
            glow: .2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Saved between streams. Tap ✕ to reset one.', style: TextStyle(color: LD.muted, fontSize: 12)),
              for (final e in state.engine.counters.entries)
                Row(children: [
                  Expanded(child: Text('🔢 {counter:${e.key}} = ${e.value}')),
                  IconButton(
                    tooltip: 'Reset',
                    onPressed: () => state.resetEngineValue(counter: e.key),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ]),
              for (final e in state.engine.variables.entries)
                Row(children: [
                  Expanded(child: Text('🧮 {var:${e.key}} = ${e.value}')),
                  IconButton(
                    tooltip: 'Clear',
                    onPressed: () => state.resetEngineValue(variable: e.key),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ]),
              TextButton(onPressed: () => state.resetEngineValue(all: true), child: const Text('Reset all')),
            ]),
          ),
        ],
      ],
    );
  }
}

class _WheelCard extends StatelessWidget {
  const _WheelCard({required this.wheel});
  final Wheel wheel;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: NeonCard(
        color: LD.purple,
        glow: .35,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(wheel.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
            FilledButton.icon(
              onPressed: () => state.spinWheel(wheel.id),
              icon: const Icon(Icons.casino_rounded, size: 18),
              label: const Text('Spin'),
            ),
            IconButton(tooltip: 'Edit', onPressed: () => _edit(context, state), icon: const Icon(Icons.edit_rounded)),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in wheel.segments)
              Chip(
                label: Text(s.action.isEmpty ? s.label : '${s.label} → ${state.engine.findRule(s.action)?.name ?? '?'}'),
              ),
          ]),
          const SizedBox(height: 6),
          const Text('Spin it from any action with the "Spin a wheel" step (e.g. on a gift or !spin).',
              style: TextStyle(color: LD.muted, fontSize: 12)),
        ]),
      ),
    );
  }

  Future<void> _edit(BuildContext context, AppState state) async {
    final name = TextEditingController(text: wheel.name);
    final segs = [for (final s in wheel.segments) WheelSegment(label: s.label, action: s.action, color: s.color)];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: LD.bg2,
          title: const Text('Edit wheel'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Wheel name')),
                const SizedBox(height: 10),
                for (var i = 0; i < segs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: segs[i].label,
                          decoration: InputDecoration(labelText: 'Slice ${i + 1}'),
                          onChanged: (v) => segs[i].label = v,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: segs[i].action.isEmpty ? '' : segs[i].action,
                          isExpanded: true,
                          dropdownColor: LD.surface2,
                          decoration: const InputDecoration(labelText: 'Runs'),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('Nothing (just show it)')),
                            for (final r in state.engine.rules)
                              DropdownMenuItem(value: r.id, child: Text(r.name, overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) => segs[i].action = v ?? '',
                        ),
                      ),
                      IconButton(
                        onPressed: segs.length > 2 ? () => setD(() => segs.removeAt(i)) : null,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ]),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: segs.length < 16 ? () => setD(() => segs.add(WheelSegment(label: 'New slice'))) : null,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add slice'),
                  ),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                state.wheels.removeWhere((w) => w.id == wheel.id);
                state.saveWheels();
                Navigator.pop(ctx);
              },
              child: const Text('Delete wheel', style: TextStyle(color: LD.red)),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                wheel
                  ..name = name.text.trim().isEmpty ? 'Wheel' : name.text.trim()
                  ..segments = segs;
                state.saveWheels();
                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
  }
}

class _SubathonCard extends StatefulWidget {
  const _SubathonCard();
  @override
  State<_SubathonCard> createState() => _SubathonCardState();
}

class _SubathonCardState extends State<_SubathonCard> {
  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sub = state.subathon;
    final left = sub.left.isNegative ? Duration.zero : sub.left;
    String fmt(Duration d) =>
        '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    Widget num(String label, int value, void Function(int) set) => SizedBox(
          width: 150,
          child: TextFormField(
            initialValue: '$value',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: label),
            onChanged: (v) {
              set(int.tryParse(v) ?? 0);
              state.saveSubathon();
            },
          ),
        );

    return NeonCard(
      color: LD.neon,
      glow: .35,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          StreamBuilder<int>(
            stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
            builder: (_, __) {
              final l = sub.left.isNegative ? Duration.zero : sub.left;
              return Text(fmt(l), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: LD.neon));
            },
          ),
          const Spacer(),
          Pill(sub.running ? '● RUNNING' : '❚❚ PAUSED', color: sub.running ? LD.neon : LD.muted),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
            onPressed: () => setState(() {
              sub.running ? sub.pause() : sub.start();
              state.saveSubathon();
            }),
            child: Text(sub.running ? 'Pause' : 'Start'),
          ),
          for (final m in const [5, 30, 60])
            OutlinedButton(onPressed: () => setState(() => state.subathonAdd(m * 60)), child: Text('+$m min')),
          OutlinedButton(onPressed: () => setState(() => state.subathonAdd(-5 * 60)), child: const Text('−5 min')),
          TextButton(
            onPressed: () => setState(() {
              sub.set(const Duration(hours: 1));
              state.saveSubathon();
            }),
            child: const Text('Reset to 1 hour'),
          ),
        ]),
        const SizedBox(height: 12),
        const Text('Time added automatically (seconds):', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 10, runSpacing: 10, children: [
          num('Per coin', sub.perCoin, (v) => sub.perCoin = v),
          num('Per follow', sub.perFollow, (v) => sub.perFollow = v),
          num('Per sub', sub.perSub, (v) => sub.perSub = v),
          num('Per share', sub.perShare, (v) => sub.perShare = v),
        ]),
        if (left == Duration.zero && !sub.running)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Timer is at 0 - add time or reset it.', style: TextStyle(color: LD.muted)),
          ),
      ]),
    );
  }
}

class _QuotesCard extends StatefulWidget {
  const _QuotesCard();
  @override
  State<_QuotesCard> createState() => _QuotesCardState();
}

class _QuotesCardState extends State<_QuotesCard> {
  final _add = TextEditingController();

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return NeonCard(
      color: LD.pink,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: state.quotesEnabled,
          onChanged: (v) => state.quotesEnabled = v,
          title: const Text('Chat commands: !quote and !quote add'),
          subtitle: const Text('!quote shows a random quote. Mods and you can add with "!quote add something funny".'),
        ),
        Row(children: [
          Expanded(child: TextField(controller: _add, decoration: const InputDecoration(labelText: 'Add a quote'))),
          IconButton(
            onPressed: () {
              if (_add.text.trim().isEmpty) return;
              state.addQuote(_add.text.trim(), by: 'me');
              _add.clear();
            },
            icon: const Icon(Icons.add_circle_rounded, color: LD.neon),
          ),
        ]),
        const SizedBox(height: 6),
        for (var i = 0; i < state.quotes.length; i++)
          Row(children: [
            Text('#${i + 1}  ', style: const TextStyle(color: LD.lime, fontWeight: FontWeight.w800)),
            Expanded(child: Text(state.quotes[i])),
            IconButton(onPressed: () => state.removeQuote(i), icon: const Icon(Icons.delete_outline_rounded, size: 18)),
          ]),
      ]),
    );
  }
}
