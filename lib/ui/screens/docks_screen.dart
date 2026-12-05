import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/chatleaf/dock_pages.dart';
import '../app_scope.dart';
import '../theme.dart';
import 'chatleaf_screen.dart' show streamApps, StreamApp, showObsDockDialog;

/// Docks: Leafious panels inside OBS, Meld, XSplit… or any browser window.
class DocksScreen extends StatefulWidget {
  const DocksScreen({super.key});
  @override
  State<DocksScreen> createState() => _DocksScreenState();
}

class _DocksScreenState extends State<DocksScreen> {
  StreamApp _app = streamApps.first;

  void _copy(String url) {
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied $url - paste it into ${_app.name}')));
  }

  void _open(String url) {
    if (Platform.isWindows) Process.run('cmd', ['/c', 'start', '', url]);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final server = state.overlay;
    final base = 'http://127.0.0.1:${server.port}/';
    final lan = server.lanAddress == null ? null : 'http://${server.lanAddress}:${server.port}/';

    return PageFrame(
      title: 'Docks',
      emoji: '🧩',
      children: [
        NeonCard(
          gradient: LD.heroGradient,
          glow: .8,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Put Leafious inside your streaming app',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 4),
            const Text('Chat, activity, stats and quick controls as panels you can dock next to your scenes.',
                style: TextStyle(color: LD.muted)),
            const SizedBox(height: 12),
            const Text('I stream with', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in streamApps)
                ChoiceChip(label: Text(a.name), selected: a == _app, onSelected: (_) => setState(() => _app = a)),
            ]),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: LD.bg.withValues(alpha: .6), borderRadius: BorderRadius.circular(12)),
              child: Text(
                _app.dock != null
                    ? 'How: ${_app.dock!.replaceAll('the ChatLeaf link', 'a dock link below')}\nAdd as many docks as you like.'
                    : '${_app.name} has no custom docks. Press "Open" on a dock below to open it in its own browser '
                        'window and place it next to ${_app.name}. For on-stream visuals use Overlays.',
                style: const TextStyle(height: 1.45),
              ),
            ),
            if (!server.running) ...[
              const SizedBox(height: 10),
              NeonButton(
                label: 'Turn on the local server',
                icon: Icons.power_settings_new_rounded,
                onPressed: () => state.setOverlaysEnabled(true),
              ),
            ],
          ]),
        ),
        const SectionTitle('Your docks', emoji: '🔗'),
        for (final d in DockPages.docks) ...[
          NeonCard(
            color: LD.purple,
            glow: .3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(d.$2, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                Expanded(child: Text(d.$3, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                Pill(d.$5, color: LD.lime),
              ]),
              const SizedBox(height: 4),
              Text(d.$4, style: const TextStyle(color: LD.muted)),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: LD.surface2, borderRadius: BorderRadius.circular(10)),
                child: SelectableText('$base${d.$1}', style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: server.running ? () => _copy('$base${d.$1}') : null,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copy dock link'),
                ),
                if (Platform.isWindows)
                  OutlinedButton.icon(
                    onPressed: server.running ? () => _open('$base${d.$1}') : null,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open'),
                  ),
                if (lan != null)
                  TextButton.icon(
                    onPressed: server.running ? () => _copy('$lan${d.$1}') : null,
                    icon: const Icon(Icons.wifi_rounded, size: 18),
                    label: const Text('Wi-Fi link (other PC / phone)'),
                  ),
              ]),
            ]),
          ),
          const SizedBox(height: 10),
        ],
        const SectionTitle('More', emoji: '🧭'),
        NeonCard(
          glow: .2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('On-stream overlays (alerts, chat box, goals, top gifters) are on the Overlays page. '
                'Bots and tools like Streamer.bot can read the live feed too.',
                style: TextStyle(color: LD.muted, height: 1.4)),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: server.running ? () => showObsDockDialog(context, state) : null,
              icon: const Icon(Icons.integration_instructions_rounded),
              label: const Text('Links for bots & tools'),
            ),
          ]),
        ),
      ],
    );
  }
}
