import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import '../../core/platform_registry.dart';
import '../../state/app_state.dart';
import '../../state/settings_store.dart';
import '../app_scope.dart';
import '../screens/live_screen.dart' show platformColor;
import '../../platforms/common/platform_auth.dart';
import '../../platforms/velora/velora_auth.dart';
import '../screens/tiktok_login_screen.dart';
import '../screens/velora_login_screen.dart';
import '../theme.dart';

/// Every platform in one place: TikTok (with sign-in), Twitch, YouTube, Kick, Velora.
/// Lives in Settings → Accounts & connections.
class ConnectionsCard extends StatefulWidget {
  const ConnectionsCard({super.key});
  @override
  State<ConnectionsCard> createState() => _ConnectionsCardState();
}

class _ConnectionsCardState extends State<ConnectionsCard> {
  final Map<PlatformId, TextEditingController> _ctrl = {};
  bool _otherTikTok = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = AppScope.read(context).store;
    for (final p in PlatformId.values) {
      _ctrl[p] ??= TextEditingController(
          text: p == PlatformId.tiktok
              ? (store.channelFor(p.name).isNotEmpty ? store.channelFor(p.name) : store.lastChannel)
              : store.channelFor(p.name));
    }
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return NeonCard(
      color: LD.purple,
      glow: .45,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Sign in to TikTok once, then type your channel for any other platform you stream on. '
            'Chat, gifts and alerts from all of them land in Leafious and ChatLeaf. Twitch, YouTube, Kick and Velora need no login to read chat.',
            style: TextStyle(color: LD.muted, height: 1.4)),
        const SizedBox(height: 14),
        _tiktok(state),
        const Divider(height: 26),
        for (final p in const [PlatformId.twitch, PlatformId.youtube, PlatformId.kick, PlatformId.velora]) _row(state, p),
      ]),
    );
  }

  Widget _badge(PlatformId p) {
    final color = platformColor(p);
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: .18), border: Border.all(color: color, width: 2)),
      child: Text(p.emoji, style: const TextStyle(fontSize: 15)),
    );
  }

  Widget _statusLine(AppState state, PlatformId p) {
    final st = state.statusOf(p);
    final (dot, msg) = switch (st.phase) {
      ConnectionPhase.connected => (LD.neon, st.message ?? 'Live'),
      ConnectionPhase.connecting || ConnectionPhase.reconnecting => (LD.gold, st.message ?? 'Connecting…'),
      ConnectionPhase.error => (LD.red, st.message ?? 'Problem'),
      ConnectionPhase.disconnected => (LD.muted, ''),
    };
    if (msg.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(left: 44, top: 4),
      child: Row(children: [
        Icon(Icons.circle, size: 8, color: dot),
        const SizedBox(width: 6),
        Expanded(child: Text(msg, style: TextStyle(color: dot == LD.muted ? LD.muted : dot, fontSize: 12))),
      ]),
    );
  }

  Widget _connectButton(AppState state, PlatformId p, VoidCallback onConnect) {
    final active = state.statusOf(p).isActive;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: active ? LD.red.withValues(alpha: .85) : platformColor(p),
        foregroundColor: (p == PlatformId.kick || p == PlatformId.velora) && !active ? Colors.black : Colors.white,
      ),
      onPressed: active ? () => state.disconnect(p) : onConnect,
      child: Text(active ? 'Stop' : 'Connect'),
    );
  }

  Widget _tiktok(AppState state) {
    const p = PlatformId.tiktok;
    final account = state.account;
    final active = state.statusOf(p).isActive;
    final viewers = state.stats.viewersBy[p];
    final useAccount = account != null && !_otherTikTok;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        _badge(p),
        const SizedBox(width: 10),
        if (useAccount) ...[
          Avatar(url: account.avatarUrl, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(account.nickname, style: const TextStyle(fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
              Text('@${account.username}', style: const TextStyle(color: LD.lime, fontSize: 12)),
            ]),
          ),
        ] else
          Expanded(
            child: TextField(
              controller: _ctrl[p],
              enabled: !active,
              decoration: const InputDecoration(isDense: true, labelText: 'TikTok', hintText: '@yourtiktok'),
              onSubmitted: (_) => _connectTikTok(state),
            ),
          ),
        const SizedBox(width: 8),
        if (viewers != null && active) Padding(padding: const EdgeInsets.only(right: 6), child: Pill('👀 $viewers', color: platformColor(p))),
        _connectButton(state, p, () => _connectTikTok(state)),
      ]),
      _statusLine(state, p),
      Padding(
        padding: const EdgeInsets.only(left: 44, top: 6),
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (account == null) ...[
            OutlinedButton.icon(
              onPressed: () => _signIn(state),
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text('Sign in with TikTok'),
            ),
            const Text('Recommended - TikTok often hides LIVE chat from signed-out viewers.', style: TextStyle(color: LD.muted, fontSize: 12)),
          ] else ...[
            if (!active)
              TextButton(
                onPressed: () => setState(() => _otherTikTok = !_otherTikTok),
                child: Text(_otherTikTok ? 'Use my account' : 'Watch another account'),
              ),
            TextButton(onPressed: active ? null : state.signOut, child: const Text('Sign out')),
          ],
        ]),
      ),
    ]);
  }

  Widget _row(AppState state, PlatformId p) {
    final active = state.statusOf(p).isActive;
    final viewers = state.stats.viewersBy[p];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _badge(p),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _ctrl[p],
              enabled: !active,
              decoration: InputDecoration(isDense: true, hintText: PlatformRegistry.of(p).channelHint, labelText: p.label),
              onSubmitted: (_) => _connectOther(state, p),
            ),
          ),
          const SizedBox(width: 8),
          if (viewers != null && active) Padding(padding: const EdgeInsets.only(right: 6), child: Pill('👀 $viewers', color: platformColor(p))),
          _connectButton(state, p, () => _connectOther(state, p)),
        ]),
        _statusLine(state, p),
        if (p == PlatformId.velora) _veloraSignIn(state) else _platformSignIn(state, p),
      ]),
    );
  }

  Widget _veloraSignIn(AppState state) {
    final me = state.veloraAccount;
    return Padding(
      padding: const EdgeInsets.only(left: 44, top: 6),
      child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (me != null) ...[
          Avatar(url: me.avatarUrl, size: 26, ring: platformColor(PlatformId.velora)),
          Text('Signed in as ${me.displayName} · alerts & sending on', style: const TextStyle(color: LD.lime, fontSize: 12)),
          TextButton(onPressed: state.veloraSignOut, child: const Text('Sign out')),
        ] else if (VeloraAuth.configured) ...[
          OutlinedButton.icon(
            onPressed: () => _veloraLogin(state),
            icon: const Icon(Icons.login_rounded, size: 18),
            label: const Text('Sign in with Velora'),
          ),
          const Text('Turns on Volts, subs, follows & raids alerts and sending chat.', style: TextStyle(color: LD.muted, fontSize: 12)),
        ] else
          const Text('Chat works now. Volts/subs alerts and sending need Leafious\'s Velora app key (coming soon).',
              style: TextStyle(color: LD.muted, fontSize: 12)),
      ]),
    );
  }

  Widget _platformSignIn(AppState state, PlatformId p) {
    final tok = PlatformAuth.token(p);
    return Padding(
      padding: const EdgeInsets.only(left: 44, top: 6),
      child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (tok != null) ...[
          Text('Signed in as ${tok.userName} · sending & mod buttons on', style: const TextStyle(color: LD.lime, fontSize: 12)),
          TextButton(
            onPressed: () {
              PlatformAuth.signOut(p);
              state.platformAuthChanged(p);
            },
            child: const Text('Sign out'),
          ),
        ] else if (PlatformAuth.configured(p))
          OutlinedButton.icon(
            onPressed: () => _platformLogin(state, p),
            icon: const Icon(Icons.login_rounded, size: 18),
            label: Text(p == PlatformId.youtube ? 'Sign in with Google (send & mod)' : 'Sign in to ${p.label} (send & mod)'),
          )
        else
          Text('Reading chat works. Sending & mod buttons need Leafious\'s ${p.label} app key (coming soon).',
              style: const TextStyle(color: LD.muted, fontSize: 12)),
      ]),
    );
  }

  Future<void> _platformLogin(AppState state, PlatformId p) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (p == PlatformId.twitch) {
        final r = await PlatformAuth.beginTwitch((account, error) {
          if (account != null) {
            state.platformAuthChanged(p);
            messenger.showSnackBar(SnackBar(content: Text('Signed in to Twitch as $account')));
          } else {
            messenger.showSnackBar(SnackBar(content: Text('Twitch sign-in: $error')));
          }
        });
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: LD.bg2,
            title: const Text('Sign in to Twitch'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Your browser opened ${r.url}. Enter this code there:'),
              const SizedBox(height: 10),
              SelectableText(r.code, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 4, color: LD.neon)),
              const SizedBox(height: 10),
              const Text('Leafious finishes by itself once you approve.', style: TextStyle(color: LD.muted)),
            ]),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
          ),
        );
      } else {
        messenger.showSnackBar(SnackBar(content: Text('Finish signing in to ${p.label} in your browser…')));
        final name = await PlatformAuth.beginBrowser(p);
        state.platformAuthChanged(p);
        messenger.showSnackBar(SnackBar(content: Text('Signed in to ${p.label} as $name')));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Bad state: ', ''))));
    }
  }

  Future<void> _veloraLogin(AppState state) async {
    final a = await Navigator.of(context)
        .push<VeloraAccount>(MaterialPageRoute<VeloraAccount>(builder: (_) => const VeloraLoginScreen()));
    if (a == null) return;
    if (_ctrl[PlatformId.velora]!.text.trim().isEmpty) _ctrl[PlatformId.velora]!.text = a.username;
    await state.veloraSignedIn(a);
  }

  Future<void> _signIn(AppState state) async {
    final a = await Navigator.of(context)
        .push<TikTokAccount>(MaterialPageRoute<TikTokAccount>(builder: (_) => const TikTokLoginScreen()));
    if (a == null) return;
    state.signedIn(a);
    if (!mounted) return;
    setState(() {
      _otherTikTok = false;
      _ctrl[PlatformId.tiktok]!.text = a.username;
    });
  }

  Future<void> _connectTikTok(AppState state) async {
    final account = state.account;
    final name = (account != null && !_otherTikTok) ? account.username : _ctrl[PlatformId.tiktok]!.text.trim().replaceFirst('@', '');
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in or type your TikTok username first')));
      return;
    }
    await state.connect(PlatformId.tiktok, name);
  }

  Future<void> _connectOther(AppState state, PlatformId p) async {
    final ch = _ctrl[p]!.text.trim();
    if (ch.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Type your ${p.label} channel first')));
      return;
    }
    await state.connect(p, ch);
  }
}

/// Small status strip for Home: which platforms are on, and a shortcut to
/// Settings → Accounts & connections.
class ConnectionsSummary extends StatelessWidget {
  const ConnectionsSummary({super.key, required this.onManage});
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return NeonCard(
      color: LD.purple,
      glow: .35,
      child: Row(children: [
        Expanded(
          child: Wrap(spacing: 8, runSpacing: 6, children: [
            for (final p in PlatformId.values)
              Pill(
                '${p.emoji} ${p.label} ${switch (state.statusOf(p).phase) {
                  ConnectionPhase.connected => '●',
                  ConnectionPhase.connecting || ConnectionPhase.reconnecting => '◌',
                  ConnectionPhase.error => '✕',
                  ConnectionPhase.disconnected => '○',
                }}',
                color: state.statusOf(p).phase == ConnectionPhase.connected ? platformColor(p) : LD.muted,
              ),
          ]),
        ),
        const SizedBox(width: 8),
        TextButton.icon(onPressed: onManage, icon: const Icon(Icons.tune_rounded, size: 18), label: const Text('Connections')),
      ]),
    );
  }
}

/// Combined audience across platforms + the end-of-stream recap button.
class AudienceCard extends StatelessWidget {
  const AudienceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.stats;
    return NeonCard(
      color: LD.cyan,
      glow: .35,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('👀', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 8),
          const Expanded(child: Text('Audience', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
          Text('${s.viewers}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: LD.cyan)),
          const SizedBox(width: 6),
          Text('peak ${s.peakViewers}', style: const TextStyle(color: LD.muted)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final e in s.viewersBy.entries) Pill('${e.key.emoji} ${e.key.label} ${e.value}', color: platformColor(e.key)),
          if (s.viewersBy.isEmpty) const Text('Connect a platform to see who is watching.', style: TextStyle(color: LD.muted)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 8, children: [
          NeonButton(
            label: 'Stream recap',
            icon: Icons.summarize_rounded,
            gradient: LD.purpleGradient,
            foreground: Colors.white,
            onPressed: () => _recap(context, state),
          ),
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  backgroundColor: LD.surface,
                  title: const Text('Start a new session?'),
                  content: const Text('Clears this stream\'s chat, stats and peaks. Viewer points stay.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('New session')),
                  ],
                ),
              );
              if (ok == true) state.newSession();
            },
            child: const Text('New session'),
          ),
        ]),
      ]),
    );
  }

  void _recap(BuildContext context, AppState state) {
    final text = state.buildRecap();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LD.surface,
        title: const Text('🍀 Stream recap'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: SelectableText(text, style: const TextStyle(height: 1.45))),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: state.buildRecap(discord: false)));
              Navigator.pop(ctx);
            },
            child: const Text('Copy as text'),
          ),
          FilledButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Recap copied - paste it in Discord')));
            },
            child: const Text('Copy for Discord'),
          ),
        ],
      ),
    );
  }
}
