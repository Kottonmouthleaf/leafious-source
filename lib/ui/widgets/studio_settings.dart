import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/app_paths.dart';
import '../../features/community.dart';
import '../../features/studio/studio_models.dart';
import '../../state/app_state.dart';
import '../app_scope.dart';
import '../screens/actions_screen.dart' show openFolder;
import '../theme.dart';

/// Settings → OBS, VTube Studio, Hotkeys & MIDI, Backup & restore.
class StudioSettings extends StatelessWidget {
  const StudioSettings({super.key});

  @override
  Widget build(BuildContext context) => const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle('OBS control', emoji: '🎥'),
        _ObsCard(),
        SectionTitle('Tips: StreamElements & Streamlabs', emoji: '💵'),
        _TipsCard(),
        SectionTitle('VTube Studio', emoji: '🧸'),
        _VTubeCard(),
        SectionTitle('Hotkeys, Stream Deck & MIDI', emoji: '⌨️'),
        _InputCard(),
        SectionTitle('Backup & restore', emoji: '💾'),
        _BackupCard(),
      ]);
}

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text.replaceFirst('Bad state: ', ''))));

class _ObsCard extends StatefulWidget {
  const _ObsCard();
  @override
  State<_ObsCard> createState() => _ObsCardState();
}

class _ObsCardState extends State<_ObsCard> {
  TextEditingController? _host, _port, _pass;
  bool _show = false;
  String? _status;

  @override
  void dispose() {
    _host?.dispose();
    _port?.dispose();
    _pass?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    _host ??= TextEditingController(text: state.obs.host);
    _port ??= TextEditingController(text: '${state.obs.port}');
    _pass ??= TextEditingController(text: state.obs.password);
    return NeonCard(
      color: LD.cyan,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Let actions switch scenes and show or hide sources. In OBS: Tools → WebSocket Server Settings → '
            'tick "Enable WebSocket server", then "Show Connect Info" for the port and password.',
            style: TextStyle(color: LD.muted, height: 1.4)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(flex: 3, child: TextField(controller: _host, decoration: const InputDecoration(labelText: 'Computer (127.0.0.1 = this PC)'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Port'))),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _pass,
          obscureText: !_show,
          decoration: InputDecoration(
            labelText: 'Password',
            suffixIcon: IconButton(icon: Icon(_show ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _show = !_show)),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          FilledButton.icon(
            icon: const Icon(Icons.link_rounded),
            label: const Text('Save & test'),
            onPressed: () async {
              state.saveObs(_host!.text, int.tryParse(_port!.text) ?? 4455, _pass!.text);
              setState(() => _status = 'Connecting…');
              try {
                final scenes = await state.obs.scenes();
                setState(() => _status = '✅ Connected - ${scenes.length} scene(s): ${scenes.take(6).join(', ')}');
              } catch (e) {
                setState(() => _status = '❌ ${'$e'.replaceFirst('Bad state: ', '')}');
              }
            },
          ),
        ]),
        if (_status != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_status!)),
      ]),
    );
  }
}

class _TipsCard extends StatefulWidget {
  const _TipsCard();
  @override
  State<_TipsCard> createState() => _TipsCardState();
}

class _TipsCardState extends State<_TipsCard> {
  TextEditingController? _se, _sl;

  @override
  void dispose() {
    _se?.dispose();
    _sl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    _se ??= TextEditingController(text: state.streamElementsJwt);
    _sl ??= TextEditingController(text: state.streamlabsToken);
    return NeonCard(
      color: LD.neon,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Get alerts and actions for tips/donations (use the "Tip / donation" trigger).\n'
            '• StreamElements: streamelements.com → your avatar → Account → Channels → "Show secrets" → copy the JWT token.\n'
            '• Streamlabs: streamlabs.com → Settings → API Settings → API Tokens → copy "Your Socket API Token".',
            style: TextStyle(color: LD.muted, height: 1.45)),
        const SizedBox(height: 10),
        TextField(controller: _se, obscureText: true, decoration: const InputDecoration(labelText: 'StreamElements JWT token')),
        const SizedBox(height: 8),
        TextField(controller: _sl, obscureText: true, decoration: const InputDecoration(labelText: 'Streamlabs socket token')),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => state.saveTipTokens(_se!.text, _sl!.text),
          icon: const Icon(Icons.link_rounded),
          label: const Text('Save & connect'),
        ),
        for (final e in state.tipStatus.entries) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${e.key}: ${e.value}')),
      ]),
    );
  }
}

class _VTubeCard extends StatefulWidget {
  const _VTubeCard();
  @override
  State<_VTubeCard> createState() => _VTubeCardState();
}

class _VTubeCardState extends State<_VTubeCard> {
  String? _status;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return NeonCard(
      color: LD.pink,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Trigger your VTube Studio expressions and animations from actions ("VTube Studio hotkey" step). '
            'In VTube Studio: Settings → "Start API" on. The first time, click Allow on the pop-up.',
            style: TextStyle(color: LD.muted, height: 1.4)),
        const SizedBox(height: 10),
        FilledButton.icon(
          icon: const Icon(Icons.link_rounded),
          label: const Text('Connect & list hotkeys'),
          onPressed: () async {
            setState(() => _status = 'Check VTube Studio for a pop-up…');
            try {
              final keys = await state.vtube.hotkeys();
              setState(() => _status = '✅ Connected - ${keys.length} hotkey(s): ${keys.take(8).join(', ')}');
            } catch (e) {
              setState(() => _status = '❌ ${'$e'.replaceFirst('Bad state: ', '')}');
            }
          },
        ),
        if (_status != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_status!)),
      ]),
    );
  }
}

class _InputCard extends StatelessWidget {
  const _InputCard();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final port = state.overlay.port;
    return NeonCard(
      color: LD.lime,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('⌨️ Hotkeys', style: TextStyle(fontWeight: FontWeight.w900)),
        const Text('Make an action with the "Hotkey" trigger (e.g. ctrl+shift+1). It works even while your game or OBS is in front.',
            style: TextStyle(color: LD.muted, height: 1.4)),
        const Divider(height: 22),
        const Text('🎛️ Stream Deck, Touch Portal, SAMMI, Streamer.bot', style: TextStyle(fontWeight: FontWeight.w900)),
        Text(
          'Any action can be run by name with a link:\nhttp://127.0.0.1:$port/api/run?action=ACTION NAME\n'
          'Stream Deck: "Website" action → paste the link → tick "GET request in background".\n'
          'List of your actions: http://127.0.0.1:$port/api/actions',
          style: const TextStyle(color: LD.muted, height: 1.4),
        ),
        const Divider(height: 22),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: state.midiEnabled,
          onChanged: (v) => state.midiEnabled = v,
          title: const Text('🎹 MIDI controller / pads', style: TextStyle(fontWeight: FontWeight.w900)),
          subtitle: Text(state.midiEnabled
              ? '${state.midi.devices} MIDI device(s). Last pad pressed: ${state.midi.lastNote ?? '-'} '
                  '(use that number in a "MIDI pad / key" trigger)'
              : 'Off. Turn on to use pads/keys as triggers (other music apps can\'t use the device while it\'s on).'),
        ),
      ]),
    );
  }
}

class _BackupCard extends StatelessWidget {
  const _BackupCard();

  static Future<Directory> _dir() async {
    final base = Platform.isWindows
        ? '${Platform.environment['LOCALAPPDATA'] ?? (await getApplicationSupportDirectory()).path}\\${AppPaths.folder}\\Backups'
        : '${(await getApplicationSupportDirectory()).path}/Backups';
    return Directory(base)..createSync(recursive: true);
  }

  Future<void> _backup(BuildContext context, AppState state) async {
    final dir = await _dir();
    final now = DateTime.now();
    final stamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File('${dir.path}${Platform.pathSeparator}leafious-backup-$stamp.json');
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert({
      'app': 'Leafious',
      'version': 1,
      'actions': state.exportRules(),
      'goals': [for (final g in state.goals) g.toJson()],
      'wheels': [for (final w in state.wheels) w.toJson()],
      'quotes': state.quotes,
      'subathon': state.subathon.toJson(),
    }));
    if (context.mounted) _snack(context, 'Saved ${file.uri.pathSegments.last}');
    openFolder(dir.path);
  }

  Future<void> _restore(BuildContext context, AppState state) async {
    final dir = await _dir();
    final files = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.json')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    if (!context.mounted) return;
    if (files.isEmpty) {
      _snack(context, 'No backups yet. Put a Leafious backup .json in the Backups folder.');
      openFolder(dir.path);
      return;
    }
    final pick = await showDialog<File>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: LD.bg2,
        title: const Text('Restore which backup?'),
        children: [
          for (final f in files.take(20))
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, f), child: Text(f.uri.pathSegments.last)),
        ],
      ),
    );
    if (pick == null) return;
    try {
      final j = jsonDecode(await pick.readAsString()) as Map<String, dynamic>;
      final n = state.importRules(j['actions'] as List? ?? const [], replace: true);
      if (j['goals'] is List) {
        state.goals = [for (final g in j['goals'] as List) Goal.fromJson((g as Map).cast<String, dynamic>())];
        state.saveGoals();
      }
      if (j['wheels'] is List) {
        state.wheels = [for (final w in j['wheels'] as List) Wheel.fromJson((w as Map).cast<String, dynamic>())];
        state.saveWheels();
      }
      if (j['quotes'] is List) {
        for (final q in j['quotes'] as List) {
          if (!state.quotes.contains('$q')) state.addQuote('$q');
        }
      }
      if (j['subathon'] is Map) {
        state.subathon.load((j['subathon'] as Map).cast<String, dynamic>());
        state.saveSubathon();
      }
      if (context.mounted) _snack(context, 'Restored $n action(s) and your wheels, goals and quotes');
    } catch (e) {
      if (context.mounted) _snack(context, 'That file could not be read ($e)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return NeonCard(
      color: LD.gold,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Save your actions, goals, wheels, quotes and timer settings to a file - to move to a new PC, '
            'share a setup, or undo a mistake.',
            style: TextStyle(color: LD.muted, height: 1.4)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: () => _backup(context, state), icon: const Icon(Icons.save_rounded), label: const Text('Back up now')),
          OutlinedButton.icon(onPressed: () => _restore(context, state), icon: const Icon(Icons.restore_rounded), label: const Text('Restore…')),
          TextButton.icon(
            onPressed: () async => openFolder((await _dir()).path),
            icon: const Icon(Icons.folder_open_rounded),
            label: const Text('Backups folder'),
          ),
        ]),
      ]),
    );
  }
}
