import 'package:flutter/material.dart';

import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import '../app_scope.dart';
import '../screens/live_screen.dart' show platformColor;
import '../theme.dart';

/// Home's main card: every platform at a glance, one tap to go live on all of
/// them. Accounts and channel names are set up in Settings → Accounts & connections.
class GoLiveCard extends StatelessWidget {
  const GoLiveCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final live = state.connectedPlatforms;
    final ready = PlatformId.values.where((p) => state.channelReady(p)).toList();
    final anyActive = state.anyActive;
    final wide = MediaQuery.sizeOf(context).width >= 700;

    return NeonCard(
      gradient: LD.heroGradient,
      glow: 0.9,
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const LeafLogo(size: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const GradientText('Leafious', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
              Text(
                live.isEmpty
                    ? 'Alerts, actions, chat & overlays for every platform'
                    : 'Live on ${live.map((p) => p.label).join(' · ')}',
                style: TextStyle(color: live.isEmpty ? LD.muted : LD.lime, fontWeight: FontWeight.w600),
              ),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Pill(live.isEmpty ? '○ OFFLINE' : '● LIVE', color: live.isEmpty ? LD.muted : LD.neon),
            if (state.stats.viewers > 0) ...[
              const SizedBox(height: 6),
              Text('👀 ${state.stats.viewers}', style: const TextStyle(color: LD.cyan, fontWeight: FontWeight.w900, fontSize: 18)),
            ],
          ]),
        ]),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: wide ? 5 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: wide ? 1.05 : 1.35,
          children: [for (final p in PlatformId.values) _PlatformTile(p)],
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: NeonButton(
              label: anyActive
                  ? 'Stop all'
                  : ready.isEmpty
                      ? 'Set up my platforms'
                      : 'Go live everywhere',
              icon: anyActive ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
              gradient: anyActive ? const LinearGradient(colors: [LD.red, Color(0xFFFF8A5B)]) : LD.neonGradient,
              expand: true,
              onPressed: () => anyActive
                  ? state.disconnectAll()
                  : ready.isEmpty
                      ? state.requestSettings()
                      : state.connectAll(),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: state.requestSettings,
            icon: const Icon(Icons.add_link_rounded),
            label: const Text('Add platforms'),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          anyActive
              ? 'Tap a tile to stop just that platform.'
              : ready.isEmpty
                  ? 'Add your TikTok, Twitch, YouTube, Kick or Velora channels to start.'
                  : 'Connects ${ready.map((p) => p.label).join(', ')}${ready.length < PlatformId.values.length ? ' · tap a grey tile to add another platform' : ''}. Tap a tile to connect just one.',
          style: const TextStyle(color: LD.muted, fontSize: 12),
        ),
      ]),
    );
  }
}

class _PlatformTile extends StatelessWidget {
  const _PlatformTile(this.p);
  final PlatformId p;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final color = platformColor(p);
    final st = state.statusOf(p);
    final active = st.isActive;
    final channel = state.channelLabel(p);
    final viewers = state.stats.viewersBy[p];
    final (dot, text) = switch (st.phase) {
      ConnectionPhase.connected => (LD.neon, viewers != null ? '$viewers watching' : 'Live'),
      ConnectionPhase.connecting || ConnectionPhase.reconnecting => (LD.gold, 'Connecting…'),
      ConnectionPhase.error => (LD.red, _short(st.message) ?? 'Problem'),
      ConnectionPhase.disconnected => (LD.muted, channel == null ? 'Not set up' : 'Ready'),
    };
    final avatar = p == PlatformId.tiktok ? state.account?.avatarUrl : (p == PlatformId.velora ? state.veloraAccount?.avatarUrl : null);

    return Tooltip(
      message: st.message ?? '',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            if (channel == null) {
              state.requestSettings();
            } else if (active) {
              state.disconnect(p);
            } else {
              state.connectSaved(only: p);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: color.withValues(alpha: st.phase == ConnectionPhase.connected ? .22 : .08),
              border: Border.all(color: color.withValues(alpha: active ? 1 : .45), width: active ? 2.2 : 1.2),
              boxShadow: st.phase == ConnectionPhase.connected ? LD.glow(color, .7) : null,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                avatar != null
                    ? Avatar(url: avatar, size: 28, ring: color)
                    : Text(p.emoji, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(p.label,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15), overflow: TextOverflow.ellipsis),
                ),
              ]),
              const Spacer(),
              Text(channel == null ? 'Tap to set up' : (p == PlatformId.youtube ? channel : '@$channel'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: LD.muted, fontSize: 12)),
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.circle, size: 9, color: dot),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: dot == LD.muted ? LD.muted : dot, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                channel == null ? 'Set up →' : (active ? 'Tap to stop' : 'Tap to connect'),
                style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  static String? _short(String? m) {
    if (m == null) return null;
    if (m.contains('not live')) return 'Not live yet';
    return m.length > 40 ? '${m.substring(0, 40)}…' : m;
  }
}
