import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../features/sound/sound_service.dart';
import '../../features/tts/kokoro.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../../features/uploads.dart';

class SoundsTtsScreen extends StatefulWidget {
  const SoundsTtsScreen({super.key});
  @override
  State<SoundsTtsScreen> createState() => _SoundsTtsScreenState();
}

class _SoundsTtsScreenState extends State<SoundsTtsScreen> {
  final _test = TextEditingController(text: 'Hello from Leafious! Thanks for the follow!');
  TextEditingController? _template;

  @override
  void dispose() {
    _test.dispose();
    _template?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tts.settings;
    _template ??= TextEditingController(text: t.chatTemplate);

    return PageFrame(
      title: 'Sounds & TTS',
      emoji: '🔊',
      children: [
        const SectionTitle('Text-to-speech', emoji: '🗣️'),
        NeonCard(
          color: LD.cyan,
          glow: .35,
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Voice enabled', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('Lets actions talk (thank-yous, welcomes, points…)'),
              value: t.enabled,
              onChanged: (v) {
                t.enabled = v;
                state.saveTts();
              },
            ),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'natural', label: Text('Natural voices'), icon: Icon(Icons.auto_awesome_rounded)),
                ButtonSegment(value: 'device', label: Text('Device voice'), icon: Icon(Icons.smartphone_rounded)),
              ],
              selected: {t.engine},
              onSelectionChanged: (v) {
                t.engine = v.first;
                state.saveTts();
              },
            ),
            const SizedBox(height: 8),
            if (t.engine == 'natural')
              FutureBuilder<String?>(
                future: Kokoro.installedDir(),
                initialData: Kokoro.cachedDir,
                builder: (context, snap) {
                  if (snap.data == null && snap.connectionState != ConnectionState.done) {
                    return const SizedBox(height: 40);
                  }
                  final installed = snap.data != null;
                  if (!installed) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: LD.bg2,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: LD.cyan.withValues(alpha: .5)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('🎙️ Natural voices', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                        const SizedBox(height: 4),
                        const Text('11 human-sounding voices that run right on this device - no internet needed once '
                            'downloaded. One-time download (about ${Kokoro.downloadMb} MB, use Wi-Fi).',
                            style: TextStyle(color: LD.muted)),
                        const SizedBox(height: 12),
                        if (Kokoro.installing) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: LinearProgressIndicator(
                              value: Kokoro.installProgress >= 1 ? null : Kokoro.installProgress,
                              minHeight: 12,
                              backgroundColor: LD.surface,
                              color: LD.neon,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('${Kokoro.installStatus ?? ''}  ${Kokoro.installProgress < 1 ? '${(Kokoro.installProgress * 100).round()}%' : ''}',
                              style: const TextStyle(color: LD.lime)),
                        ] else ...[
                          if (Kokoro.installStatus != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(Kokoro.installStatus!, style: const TextStyle(color: LD.gold)),
                            ),
                          NeonButton(
                            label: 'Download natural voices',
                            icon: Icons.download_rounded,
                            onPressed: () => Kokoro.install(() {
                              if (mounted) setState(() {});
                            }),
                          ),
                        ],
                        const SizedBox(height: 8),
                        const Text('Until then, the device voice is used.', style: TextStyle(color: LD.muted, fontSize: 12)),
                      ]),
                    );
                  }
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Tap a voice to hear it. Works offline.', style: TextStyle(color: LD.muted)),
                    if (state.tts.naturalProblem != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(state.tts.naturalProblem!, style: const TextStyle(color: LD.gold)),
                      ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final v in Kokoro.voices)
                        ChoiceChip(
                          selected: Kokoro.byId(t.voice).sid == v.sid,
                          label: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${v.flag} ${v.name}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(v.style, style: const TextStyle(fontSize: 11, color: LD.muted)),
                          ]),
                          onSelected: (_) {
                            t.voice = v.id;
                            state.saveTts();
                            state.tts.preview(v.id);
                          },
                        ),
                    ]),
                    const SizedBox(height: 8),
                  ]);
                },
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Read all chat out loud'),
              value: t.readChat,
              onChanged: (v) {
                t.readChat = v;
                state.saveTts();
              },
            ),
            if (t.readChat) ...[
              TextField(
                controller: _template,
                decoration: const InputDecoration(labelText: 'How chat is read', helperText: '{nickname} {comment}'),
                onChanged: (v) {
                  t.chatTemplate = v;
                  state.saveTts();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Only followers'),
                value: t.followersOnly,
                onChanged: (v) {
                  t.followersOnly = v;
                  state.saveTts();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Skip !commands'),
                value: t.skipCommands,
                onChanged: (v) {
                  t.skipCommands = v;
                  state.saveTts();
                },
              ),
            ],
            _slider('Speed', t.rate, 0.1, 1.0, (v) {
              t.rate = v;
              state.saveTts();
            }),
            _slider('Volume', t.volume, 0, 1, (v) {
              t.volume = v;
              state.saveTts();
            }),
            if (t.engine == 'device')
              _slider('Pitch', t.pitch, 0.5, 2.0, (v) {
                t.pitch = v;
                state.saveTts();
              }),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: _test, decoration: const InputDecoration(labelText: 'Test sentence'))),
              const SizedBox(width: 10),
              NeonButton(label: 'Speak', icon: Icons.volume_up_rounded, onPressed: () => state.tts.say(_test.text)),
            ]),
          ]),
        ),
        const SectionTitle('Alert sounds', emoji: '🎵'),
        NeonCard(
          color: LD.gold,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sounds enabled', style: TextStyle(fontWeight: FontWeight.w800)),
              value: state.sound.enabled,
              onChanged: (v) => state.saveSound(enabled: v),
            ),
            _slider('Volume', state.sound.volume, 0, 1, (v) => state.saveSound(volume: v)),
            const SizedBox(height: 6),
            const Text('Tap to preview. Pick these in any action with "Play sound".', style: TextStyle(color: LD.muted)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in SoundService.builtIn)
                SizedBox(
                  width: 104,
                  child: NeonCard(
                    color: LD.gold,
                    glow: .2,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    onTap: () => state.playSound(s.id),
                    child: Column(children: [
                      Text(s.emoji, style: const TextStyle(fontSize: 28)),
                      const SizedBox(height: 4),
                      Text(s.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
            ]),
          ]),
        ),
        if (AppMode.isDesktop) const SectionTitle('Your own sounds', emoji: '🎧'),
        if (AppMode.isDesktop) NeonCard(
          color: LD.purple,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Add any .mp3 or .wav (meme sounds, your own voice, music stings). '
                'Tap Upload, pick your files, and they show up in every "Play sound" list.',
                style: TextStyle(color: LD.muted)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              NeonButton(
                label: 'Upload sounds',
                icon: Icons.upload_rounded,
                onPressed: () async {
                  final ids = await Uploads.sounds();
                  if (!mounted) return;
                  setState(() {});
                  if (ids.isNotEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added ${ids.length} sound${ids.length == 1 ? '' : 's'}')));
                  }
                },
              ),
              if (Platform.isWindows)
                NeonButton(
                  label: 'Open my sounds folder',
                  icon: Icons.folder_open_rounded,
                  gradient: LD.purpleGradient,
                  foreground: Colors.white,
                  onPressed: () async => Process.run('explorer.exe', [await SoundService.customFolder()]),
                ),
              NeonButton(
                label: 'Refresh',
                icon: Icons.refresh_rounded,
                onPressed: () async {
                  await SoundService.scanCustom();
                  if (mounted) setState(() {});
                },
              ),
            ]),
            const SizedBox(height: 12),
            if (SoundService.custom.isEmpty)
              const Text('No custom sounds yet.', style: TextStyle(color: LD.muted))
            else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in SoundService.custom)
                  ActionChip(
                    avatar: const Text('🎧'),
                    label: Text(s.label),
                    onPressed: () => state.playSound(s.id),
                  ),
              ]),
          ]),
        ),
      ],
    );
  }

  Widget _slider(String label, double value, double min, double max, ValueChanged<double> onChanged) => Row(children: [
        SizedBox(width: 70, child: Text(label, style: const TextStyle(color: LD.muted))),
        Expanded(child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged)),
      ]);
}
