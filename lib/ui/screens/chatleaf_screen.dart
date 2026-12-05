import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/app_log.dart';
import '../../platforms/tiktok/web/web_env.dart';
import '../../state/app_state.dart';
import '../app_scope.dart';
import '../theme.dart';
import 'live_screen.dart';

/// ChatLeaf inside Leafious: the real ChatLeaf panel, served by Leafious's
/// local server and fed by Leafious's connections. The same link works as an
/// OBS Custom Browser Dock.
class ChatLeafScreen extends StatefulWidget {
  const ChatLeafScreen({super.key});
  @override
  State<ChatLeafScreen> createState() => _ChatLeafScreenState();
}

class _ChatLeafScreenState extends State<ChatLeafScreen> {
  // The panel is only created the first time this tab is actually shown,
  // never at app start (all tabs are built up front).
  bool _started = false;
  Future<void>? _ready;
  InAppWebViewController? _web;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!_started && TickerMode.of(context)) {
      _started = true;
      _ready = WebEnv.ensure();
      AppLog.i('chatleaf: panel opened');
    }

    return Scaffold(
      body: Container(
        color: LD.bg,
        child: SafeArea(
          child: Column(children: [
            _bar(context, state),
            Expanded(child: _body(state)),
          ]),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, AppState state) => Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        decoration: BoxDecoration(
          color: LD.bg2,
          border: Border(bottom: BorderSide(color: LD.neon.withValues(alpha: .18))),
        ),
        child: Row(children: [
          const Text('🍃', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          const GradientText('ChatLeaf', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const Spacer(),
          TextButton.icon(
            onPressed: state.overlay.running ? () => showObsDockDialog(context, state) : null,
            icon: const Icon(Icons.dock_rounded, size: 18),
            label: const Text('Use in OBS & more'),
          ),
          IconButton(
            tooltip: 'Reload',
            onPressed: () => _web?.reload(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Classic Leafious chat',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LiveScreen())),
            icon: const Icon(Icons.view_list_rounded),
          ),
        ]),
      );

  Widget _body(AppState state) {
    if (!_started) return const SizedBox();
    if (!state.overlay.running) {
      return _message(
        'ChatLeaf runs on Leafious\'s local server, which is switched off.',
        NeonButton(
          label: 'Turn it on',
          icon: Icons.power_settings_new_rounded,
          onPressed: () async {
            await state.setOverlaysEnabled(true);
            if (mounted) setState(() {});
          },
        ),
      );
    }
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!WebEnv.available) {
          return _message(
            WebEnv.problem ?? 'The built-in browser is not available.',
            NeonButton(
              label: 'Use classic chat',
              icon: Icons.view_list_rounded,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LiveScreen())),
            ),
          );
        }
        return InAppWebView(
          webViewEnvironment: WebEnv.env,
          initialUrlRequest: URLRequest(url: WebUri(state.chatleafUrl)),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            transparentBackground: false,
            supportZoom: false,
            disableContextMenu: false,
          ),
          onWebViewCreated: (c) => _web = c,
          onReceivedError: (c, req, err) {
            if (req.isForMainFrame ?? true) AppLog.i('chatleaf: load error ${err.description}');
          },
        );
      },
    );
  }

  Widget _message(String text, Widget action) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: NeonCard(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4)),
              const SizedBox(height: 14),
              action,
            ]),
          ),
        ),
      );
}

/// One streaming app and how to add Leafious to it.
class StreamApp {
  const StreamApp(this.name, this.dock, this.overlay);
  final String name;

  /// How to keep ChatLeaf inside the app (null = no docks in that app).
  final String? dock;
  final String overlay;
}

const streamApps = [
  StreamApp('OBS Studio', 'Docks → Custom Browser Docks… → Dock Name "ChatLeaf", paste the ChatLeaf link → Apply.',
      'Sources → + → Browser → paste an overlay link. Width 1920, height 1080.'),
  StreamApp('Streamlabs Desktop', null, 'Add Source → Browser Source → paste an overlay link. Width 1920, height 1080.'),
  StreamApp('TikTok LIVE Studio', null, 'Add source → Link → paste an overlay link.'),
  StreamApp('Meld Studio', 'Add a Browser dock and paste the ChatLeaf link.', 'Layers → + → Browser → paste an overlay link.'),
  StreamApp('XSplit Broadcaster', 'Extensions → Add Custom Extension → paste the ChatLeaf link.',
      'Add Source → Webpage → paste an overlay link.'),
  StreamApp('vMix', null, 'Add Input → Web Browser → paste an overlay link.'),
  StreamApp('PRISM Live Studio', null, 'Add a Web (browser) source → paste an overlay link.'),
  StreamApp('Any other app', null,
      'If your app can show a web page / browser source, paste an overlay link there. Background is transparent.'),
];

void _openInBrowser(String url) {
  if (Platform.isWindows) {
    Process.run('cmd', ['/c', 'start', '', url]);
  }
}

/// Step-by-step for every streaming app: ChatLeaf as a dock, overlays, and
/// links for other tools and bots.
Future<void> showObsDockDialog(BuildContext context, AppState state) {
  final url = state.chatleafUrl;
  final lanUrl = state.overlay.lanAddress == null ? null : 'http://${state.overlay.lanAddress}:${state.overlay.port}/chatleaf/';
  final overlays = [
    ('Spotlight (message you put on stream)', '${url}overlay.html'),
    ('All chat as bubbles', '${url}overlay.html?mode=chat'),
    ('Gifts, subs & raids', '${url}overlay.html?mode=alerts'),
  ];
  var app = streamApps.first;

  void copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
  }

  Widget linkRow(String label, String link, {bool big = false, bool open = false}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: big ? 15 : 13)),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: LD.surface2, borderRadius: BorderRadius.circular(10)),
                child: SelectableText(link, style: const TextStyle(fontSize: 13)),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => copy(link), child: const Text('Copy')),
            if (open && Platform.isWindows) ...[
              const SizedBox(width: 6),
              IconButton(tooltip: 'Open in my browser', onPressed: () => _openInBrowser(link), icon: const Icon(Icons.open_in_new_rounded)),
            ],
          ]),
        ]),
      );

  Widget step(String title, String text) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: LD.lime)),
          const SizedBox(height: 2),
          Text(text, style: const TextStyle(height: 1.45)),
        ]),
      );

  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        backgroundColor: LD.bg2,
        title: const Text('Use Leafious in your streaming app', style: TextStyle(fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              const Text('I stream with', style: TextStyle(color: LD.muted)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final a in streamApps)
                  ChoiceChip(label: Text(a.name), selected: a == app, onSelected: (_) => setD(() => app = a)),
              ]),
              const Divider(height: 24),
              linkRow('ChatLeaf link (all your chat)', url, big: true, open: true),
              step('ChatLeaf inside ${app.name}',
                  app.dock ?? '${app.name} has no custom docks. Keep ChatLeaf open in Leafious, or press ↗ to open it in a browser window next to ${app.name}.'),
              step('Overlays in ${app.name}', app.overlay),
              for (final o in overlays) linkRow(o.$1, o.$2),
              const SizedBox(height: 6),
              const Text('Leafious\'s own alert, chat, goal and top-gifter overlays are on the Overlays page.',
                  style: TextStyle(color: LD.muted, fontSize: 12)),
              if (lanUrl != null) ...[
                const Divider(height: 24),
                linkRow('Streaming from another PC, tablet or phone on your Wi-Fi?', lanUrl),
                const Text('Open this on that device. Windows may ask once to allow Leafious on private networks - click Allow.',
                    style: TextStyle(color: LD.muted, fontSize: 12)),
              ],
              const Divider(height: 24),
              const Text('For bots & other tools (Streamer.bot, SAMMI, Touch Portal, your own scripts)',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              linkRow('Live events (Server-Sent Events: pchat, pevent, pviewers, pstatus)', '${url.replaceFirst('chatleaf/', '')}events'),
              linkRow('Overlay events (WebSocket)', 'ws://127.0.0.1:${state.overlay.port}/ws'),
              linkRow('Platform status (GET, JSON)', '${url.replaceFirst('chatleaf/', '')}api/state'),
              const Text(
                  'Send chat from a tool: POST /api/send with {"platform":"velora","text":"hi"} (platforms you are signed in to).',
                  style: TextStyle(color: LD.muted, fontSize: 12)),
              const SizedBox(height: 10),
              const Text('Keep Leafious open while you stream (it can be minimized).', style: TextStyle(color: LD.muted)),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
      ),
    ),
  );
}
