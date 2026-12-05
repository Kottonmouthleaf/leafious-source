import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/app_log.dart';
import '../../features/update/update_service.dart';
import '../theme.dart';

/// The "Update available" pop-up. One button does everything.
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info, String current,
    {required VoidCallback onSkip}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(info: info, current: current, onSkip: onSkip),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.info, required this.current, required this.onSkip});
  final UpdateInfo info;
  final String current;
  final VoidCallback onSkip;
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress;
  String? _status;
  String? _error;

  Future<void> _update() async {
    final info = widget.info;
    // Phones: hand the download to the browser (Android installs the .apk
    // from there; iPhone updates come from the App Store).
    if (!Platform.isWindows || info.downloadUrl == null) {
      await InAppBrowser.openWithSystemBrowser(url: WebUri(info.downloadUrl ?? info.pageUrl));
      if (mounted) {
        setState(() => _status = Platform.isAndroid
            ? 'Downloading in your browser. When it finishes, tap the file and choose Install.'
            : 'Opened the download page.');
      }
      return;
    }
    setState(() {
      _progress = 0;
      _status = 'Downloading update…';
      _error = null;
    });
    try {
      final path = await UpdateService.download(info, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      setState(() => _status = 'Installing… Leafious will close, swap in the new version and reopen by itself.');
      await Future<void>.delayed(const Duration(milliseconds: 900));
      await UpdateService.installWindows(path, fromVersion: widget.current);
    } catch (e) {
      AppLog.e('update failed: $e');
      if (mounted) {
        setState(() {
          _progress = null;
          _status = null;
          _error = 'The update couldn\'t download. Check your internet and try again, or tap "Download page".';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final busy = _progress != null;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: NeonCard(
          gradient: LD.heroGradient,
          glow: 1,
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const LeafLogo(size: 84),
            const SizedBox(height: 14),
            const GradientText('Update available!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Pill('You have ${widget.current}', color: LD.muted),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward_rounded, color: LD.lime)),
              Pill('New ${info.version}', color: LD.neon),
            ]),
            if (info.notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text("WHAT'S NEW", style: TextStyle(color: LD.lime, fontWeight: FontWeight.w900, letterSpacing: 1.4, fontSize: 12)),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(info.notes.replaceAll(RegExp(r'^#+\s*', multiLine: true), ''), style: const TextStyle(height: 1.45)),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: LD.bg2, borderRadius: BorderRadius.circular(12)),
              child: const Row(children: [
                Icon(Icons.verified_user_rounded, color: LD.neon, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text('The old version is removed for you. Your settings, sign-ins, actions and sounds stay exactly as they are.',
                      style: TextStyle(fontSize: 13, height: 1.35)),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            if (busy) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(value: _progress, minHeight: 14, backgroundColor: LD.bg2, color: LD.neon),
              ),
              const SizedBox(height: 8),
              Text('${((_progress ?? 0) * 100).round()}%', style: const TextStyle(color: LD.lime, fontWeight: FontWeight.w800)),
            ],
            if (_status != null) ...[
              const SizedBox(height: 6),
              Text(_status!, textAlign: TextAlign.center, style: const TextStyle(color: LD.muted)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: LD.red)),
            ],
            const SizedBox(height: 16),
            NeonButton(
              label: busy ? 'Updating…' : 'Update now',
              icon: Icons.system_update_alt_rounded,
              expand: true,
              big: true,
              onPressed: busy ? null : _update,
            ),
            const SizedBox(height: 8),
            if (!busy)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
                if (_error != null)
                  TextButton(
                    onPressed: () => InAppBrowser.openWithSystemBrowser(url: WebUri(info.pageUrl)),
                    child: const Text('Download page'),
                  ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    widget.onSkip();
                    Navigator.pop(context);
                  },
                  child: const Text('Skip this version', style: TextStyle(color: LD.muted)),
                ),
              ]),
          ]),
        ),
      ),
    );
  }
}
