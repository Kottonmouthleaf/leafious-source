import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/overlay/overlay_pages.dart';
import '../../features/studio/media_library.dart';
import '../../features/uploads.dart';
import '../app_scope.dart';
import '../theme.dart';
import 'chatleaf_screen.dart';

class OverlaysScreen extends StatelessWidget {
  const OverlaysScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final server = state.overlay;

    void copy(String url) {
      Clipboard.setData(ClipboardData(text: url));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied $url')));
    }

    return PageFrame(
      title: 'Overlays',
      emoji: '📺',
      children: [
        NeonCard(
          gradient: LD.heroGradient,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(
                child: Text('Show alerts, chat, goals and top gifters on your stream',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              Switch(value: server.running, onChanged: (v) => state.setOverlaysEnabled(v)),
            ]),
            const SizedBox(height: 6),
            Text(
              server.running
                  ? 'Overlays are on. ${server.viewers} overlay${server.viewers == 1 ? '' : 's'} connected.'
                  : (server.error ?? 'Overlays are off.'),
              style: TextStyle(color: server.running ? LD.lime : LD.muted),
            ),
            const SizedBox(height: 12),
            NeonButton(label: 'Send test alert', icon: Icons.celebration_rounded, onPressed: server.running ? state.testOverlayAlert : null),
          ]),
        ),
        const SizedBox(height: 12),
        NeonCard(
          color: LD.cyan,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('🍃 ChatLeaf in OBS, Streamlabs, Meld & more', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 4),
            const Text('Step-by-step for your streaming app: ChatLeaf as a dock, ChatLeaf overlays, Wi-Fi links for a second PC or phone, and live event links for bots and tools.',
                style: TextStyle(color: LD.muted)),
            const SizedBox(height: 10),
            NeonButton(
              label: 'Set up my streaming app',
              icon: Icons.dock_rounded,
              onPressed: server.running ? () => showObsDockDialog(context, state) : null,
            ),
          ]),
        ),
        const SectionTitle('How to add one', emoji: '🧭'),
        const NeonCard(
          glow: .2,
          child: Text(
            '1. Copy a link below.\n'
            '2. TikTok LIVE Studio: Add source → Link → paste.\n'
            '   OBS / Streamlabs / Meld / XSplit / vMix / PRISM: add a Browser (web page) source → paste.\n'
            '3. Set the size shown on the card. Background is transparent.\n\n'
            'Same computer as Leafious → use the "This PC" link.\n'
            'Leafious on your phone and streaming from a PC → use the "Wi-Fi" link (both on the same Wi-Fi).',
            style: TextStyle(height: 1.5),
          ),
        ),
        const SectionTitle('Your overlay links', emoji: '🔗'),
        for (final o in OverlayPages.overlays) ...[
          NeonCard(
            color: LD.purple,
            glow: .3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(o.$2, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                Pill(o.$4, color: LD.lime),
              ]),
              const SizedBox(height: 4),
              Text(o.$3, style: const TextStyle(color: LD.muted)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ActionChip(
                  avatar: const Icon(Icons.computer_rounded, size: 18),
                  label: const Text('Copy "This PC" link'),
                  onPressed: server.running ? () => copy(server.url(o.$1)) : null,
                ),
                ActionChip(
                  avatar: const Icon(Icons.palette_rounded, size: 18),
                  label: const Text('Customize'),
                  onPressed: server.running ? () => showOverlayStyler(context, server.url(o.$1), o.$2) : null,
                ),
                if (server.lanAddress != null)
                  ActionChip(
                    avatar: const Icon(Icons.wifi_rounded, size: 18),
                    label: const Text('Copy Wi-Fi link'),
                    onPressed: server.running ? () => copy(server.url(o.$1, lan: true)) : null,
                  ),
              ]),
              if (server.running) ...[
                const SizedBox(height: 6),
                SelectableText(server.url(o.$1, lan: server.lanAddress != null),
                    style: const TextStyle(color: LD.muted, fontSize: 12)),
              ],
            ]),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}


/// Colors, font and size for any overlay - builds the link with the options.
Future<void> showOverlayStyler(BuildContext context, String baseUrl, String title) {
  const colors = ['39ff14', '25f4ee', 'b04cff', 'ff4fd8', 'ffd35a', 'ff5a3c', 'ffffff', '53fc18'];
  const fonts = ['', 'Poppins', 'Bangers', 'Press Start 2P', 'Montserrat', 'Bebas Neue', 'Fredoka', 'Orbitron'];
  var accent = '', font = '', size = 1.0, box = 86.0, logo = '';
  String url() {
    final q = <String>[
      if (logo.isNotEmpty) 'logo=${Uri.encodeComponent(logo)}',
      if (accent.isNotEmpty) 'accent=$accent',
      if (font.isNotEmpty) 'font=${Uri.encodeComponent(font)}',
      if (size != 1.0) 'size=${size.toStringAsFixed(2)}',
      if (box != 86.0) 'box=${box.round()}',
    ];
    if (q.isEmpty) return baseUrl;
    return '$baseUrl${baseUrl.contains('?') ? '&' : '?'}${q.join('&')}';
  }

  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        backgroundColor: LD.bg2,
        title: Text('Style: $title'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              const Text('Glow color'),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in colors)
                  GestureDetector(
                    onTap: () => setD(() => accent = accent == c ? '' : c),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Color(int.parse('ff$c', radix: 16)),
                        shape: BoxShape.circle,
                        border: Border.all(color: accent == c ? Colors.white : Colors.transparent, width: 3),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: font,
                dropdownColor: LD.surface2,
                decoration: const InputDecoration(labelText: 'Font'),
                items: [for (final f in fonts) DropdownMenuItem(value: f, child: Text(f.isEmpty ? 'Default' : f))],
                onChanged: (v) => setD(() => font = v ?? ''),
              ),
              const SizedBox(height: 14),
              Text('Size ${(size * 100).round()}%'),
              Slider(value: size, min: .6, max: 2, divisions: 14, onChanged: (v) => setD(() => size = v)),
              Text('Box darkness ${box.round()}%'),
              Slider(value: box, min: 0, max: 100, divisions: 20, onChanged: (v) => setD(() => box = v)),
              const SizedBox(height: 6),
              const Text('Your own logo / picture (replaces the 4Leaf logo in alerts)'),
              FutureBuilder<List<String>>(
                future: MediaLibrary.list(),
                builder: (_, snap) {
                  final imgs = [for (final f in snap.data ?? const <String>[]) if (!MediaLibrary.isVideo(f)) f];
                  return Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    DropdownButton<String>(
                      value: imgs.contains(logo) ? logo : '',
                      dropdownColor: LD.surface2,
                      items: [
                        const DropdownMenuItem(value: '', child: Text('4Leaf logo')),
                        for (final f in imgs) DropdownMenuItem(value: f, child: Text(f, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setD(() => logo = v ?? ''),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final names = await Uploads.media(imagesOnly: true);
                        if (names.isNotEmpty) setD(() => logo = names.first);
                      },
                      icon: const Icon(Icons.upload_rounded, size: 18),
                      label: const Text('Upload picture'),
                    ),
                  ]);
                },
              ),
              const SizedBox(height: 6),
              SelectableText(url(), style: const TextStyle(color: LD.lime, fontSize: 12)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          FilledButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: url()));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Styled link copied')));
            },
            child: const Text('Copy styled link'),
          ),
        ],
      ),
    ),
  );
}
