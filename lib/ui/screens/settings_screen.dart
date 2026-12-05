import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_log.dart';
import '../../core/app_mode.dart';
import '../../mobile/mobile_settings.dart';
import '../../core/version.dart';
import '../../features/update/update_service.dart';
import '../widgets/platforms_card.dart';
import '../widgets/studio_settings.dart';
import '../widgets/update_dialog.dart';

import '../../state/app_state.dart';
import '../app_scope.dart';
import '../theme.dart';
import 'web_page_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  TextEditingController? _blocked;
  TextEditingController? _key;
  bool _showKey = false;

  @override
  void dispose() {
    _blocked?.dispose();
    _key?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    _blocked ??= TextEditingController(text: state.blockedTerms.join('\n'));
    _key ??= TextEditingController(text: state.secrets['eulerApiKey'] ?? '');

    return PageFrame(
      title: 'Settings',
      emoji: '⚙️',
      children: [
        const SectionTitle('Accounts & connections', emoji: '🔌'),
        const ConnectionsCard(),
        if (AppMode.isDesktop) const StudioSettings(),
        if (AppMode.isMobile) const MobileSettingsCard(),
        const SectionTitle('TikTok connection method', emoji: '📡'),
        NeonCard(
          color: LD.cyan,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            RadioGroup<String>(
              groupValue: state.transport,
              onChanged: (v) => state.transport = v ?? 'builtin',
              child: const Column(children: [
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: 'builtin',
                  title: Text('Built-in  (recommended)', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('Works out of the box. No accounts, keys or extra websites.'),
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: 'euler',
                  title: Text('Backup relay (Euler Stream)'),
                  subtitle: Text('Only if Built-in has trouble. Needs a free key - we walk you through it.'),
                ),
              ]),
            ),
            if (state.transport == 'euler') ...[
              const Divider(height: 24),
              const Text('1. Tap "Get my free key", sign up, and copy your API key.\n2. Paste it below. Done.',
                  style: TextStyle(height: 1.5)),
              const SizedBox(height: 10),
              NeonButton(
                label: 'Get my free key',
                icon: Icons.vpn_key_rounded,
                gradient: LD.purpleGradient,
                foreground: Colors.white,
                onPressed: () => _openEuler(state),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _key,
                obscureText: !_showKey,
                decoration: InputDecoration(
                  labelText: 'Paste key here',
                  suffixIcon: IconButton(
                    icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _showKey = !_showKey),
                  ),
                ),
                onChanged: (v) => state.setSecret('eulerApiKey', v),
              ),
            ],
          ]),
        ),
        const SectionTitle('Moderation', emoji: '🛡️'),
        NeonCard(
          color: LD.red,
          glow: .25,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Blocked words - one per line. Matching chat is flagged red, kept off the overlay and never read out loud. '
                'Catches tricks like sp4ces and l33t.'),
            const SizedBox(height: 10),
            TextField(controller: _blocked, minLines: 4, maxLines: 10, decoration: const InputDecoration(hintText: 'word one\nword two')),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: NeonButton(
                label: 'Save words',
                icon: Icons.save_rounded,
                onPressed: () {
                  state.setBlockedTerms(_blocked!.text.split('\n'));
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('Saved ${state.blockedTerms.length} blocked words')));
                },
              ),
            ),
          ]),
        ),
        const SectionTitle('Updates', emoji: '⬆️'),
        NeonCard(
          color: LD.neon,
          glow: .3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('You have Leafious $appVersion', style: const TextStyle(fontWeight: FontWeight.w800))),
              NeonButton(label: 'Check now', icon: Icons.refresh_rounded, onPressed: () => _checkUpdates(state)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tell me when an update is out'),
              value: state.store.autoUpdateCheck,
              onChanged: (v) => setState(() => state.store.autoUpdateCheck = v),
            ),
          ]),
        ),
        const SectionTitle('Report a problem', emoji: '🩺'),
        const _ReportCard(),
        const SectionTitle('About', emoji: '🍀'),
        NeonCard(
          color: LD.purple,
          glow: .5,
          child: Column(children: [
            Image.asset('assets/images/fourleaf_logo.png', height: 200),
            const SizedBox(height: 10),
            GradientText('Leafious $appVersion', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const Text('4Leaf Software & Development', style: TextStyle(color: LD.muted)),
            const SizedBox(height: 6),
            const Text('TikTok, Twitch, YouTube, Kick and Velora.', style: TextStyle(color: LD.muted, fontSize: 12)),
          ]),
        ),
      ],
    );
  }

  Future<void> _checkUpdates(AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Checking for updates…')));
    final info = await UpdateService.check(appVersion);
    if (!mounted) return;
    messenger.hideCurrentSnackBar();
    if (info == null) {
      messenger.showSnackBar(SnackBar(content: Text('You\'re up to date (Leafious $appVersion) 🍀')));
      return;
    }
    await showUpdateDialog(context, info, appVersion, onSkip: () => state.store.skippedVersion = info.version);
  }

  void _openEuler(AppState state) {
    final paste = TextEditingController(text: state.secrets['eulerApiKey'] ?? '');
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => WebPageScreen(
        title: 'Get your free key',
        url: 'https://www.eulerstream.com/dashboard',
        footer: Container(
          color: LD.surface,
          padding: const EdgeInsets.all(12),
          child: SafeArea(
            top: false,
            child: Row(children: [
              Expanded(child: TextField(controller: paste, decoration: const InputDecoration(labelText: 'Paste your key'))),
              const SizedBox(width: 10),
              NeonButton(
                label: 'Use key',
                onPressed: () {
                  state.setSecret('eulerApiKey', paste.text);
                  _key?.text = paste.text.trim();
                  Navigator.pop(ctx);
                },
              ),
            ]),
          ),
        ),
      ),
    ));
  }
}


/// "Report a problem": the streamer describes what went wrong, then copies the
/// report or saves it as a file and sends it to 4Leaf. Nothing is sent
/// anywhere automatically.
class _ReportCard extends StatefulWidget {
  const _ReportCard();

  @override
  State<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends State<_ReportCard> {
  final _notes = TextEditingController();
  String? _savedTo;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  String _report() {
    final b = StringBuffer()
      ..writeln('LEAFIOUS PROBLEM REPORT')
      ..writeln('Version: $appVersion')
      ..writeln('Computer: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}')
      ..writeln('Date: ${DateTime.now()}')
      ..writeln()
      ..writeln('=== What happened (from the streamer) ===')
      ..writeln(_notes.text.trim().isEmpty ? '(no notes written)' : _notes.text.trim())
      ..writeln()
      ..writeln(AppLog.report());
    return b.toString();
  }

  static String _desktop() {
    final env = Platform.environment;
    final sep = Platform.pathSeparator;
    for (final base in [env['OneDrive'], env['OneDriveConsumer'], env['USERPROFILE'], env['HOME']]) {
      if (base == null || base.isEmpty) continue;
      final d = Directory('$base${sep}Desktop');
      if (d.existsSync()) return d.path;
    }
    return Directory.systemTemp.path;
  }

  Future<void> _save() async {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'Leafious-report-${now.year}-${two(now.month)}-${two(now.day)}-${two(now.hour)}${two(now.minute)}.txt';
    final path = '${_desktop()}${Platform.pathSeparator}$name';
    try {
      await File(path).writeAsString(_report());
      setState(() => _savedTo = path);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save the report: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final crashed = !AppLog.previousRunEndedCleanly;
    return NeonCard(
      color: crashed ? LD.red : LD.cyan,
      glow: .3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          crashed
              ? 'Leafious closed unexpectedly last time. If something went wrong, tell us below. What happened is added to the report automatically.'
              : 'Something not working right? Tell us what happened, then copy or save the report and send it to 4Leaf.',
          style: TextStyle(color: crashed ? LD.red : LD.text, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'What went wrong?',
            hintText: 'e.g. During my stream the gift alerts stopped after about an hour…',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          NeonButton(
            label: 'Copy report',
            icon: Icons.copy_rounded,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _report()));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Report copied. Paste it in a message to 4Leaf.')));
            },
          ),
          if (AppMode.isDesktop) NeonButton(
            label: 'Save report to Desktop',
            icon: Icons.save_alt_rounded,
            gradient: LD.purpleGradient,
            foreground: Colors.white,
            onPressed: _save,
          ),
          if (Platform.isWindows && AppLog.folder != null)
            TextButton.icon(
              onPressed: () => Process.run('explorer.exe', [AppLog.folder!]),
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: const Text('Open log folder'),
            ),
        ]),
        if (_savedTo != null) ...[
          const SizedBox(height: 10),
          Text('Saved: $_savedTo', style: const TextStyle(color: LD.lime, fontSize: 12)),
          if (Platform.isWindows)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Process.run('explorer.exe', ['/select,', _savedTo!]),
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('Show the file'),
              ),
            ),
        ],
        const SizedBox(height: 6),
        const Text('Send the report to 4Leaf by message or email. Nothing is sent automatically.',
            style: TextStyle(color: LD.muted, fontSize: 12)),
      ]),
    );
  }
}
