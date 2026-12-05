import 'package:flutter/material.dart';

import '../../core/live_event.dart';
import '../../state/app_state.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/simulate_menu.dart';

Color platformColor(PlatformId p) => Color(p.colorValue);

/// One chat for every platform (ChatLeaf inside Leafious).
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  PlatformId? _platform; // null = all
  String _lens = 'all';
  String _search = '';

  static const _lenses = [
    ('all', 'Everything'),
    ('questions', 'Questions'),
    ('first', 'New faces'),
    ('mods', 'Mods & subs'),
    ('support', 'Gifts & support'),
    ('flagged', '🚩 Flagged'),
    ('debug', 'Debug'),
  ];

  static final _question = RegExp(r'\?\s*$|^(how|what|why|when|where|who|which|do|does|is|are|can|will)\b', caseSensitive: false);

  bool _keep(LiveEvent e, AppState state) {
    if (_platform != null && e.platform != _platform) return false;
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      final inText = e is ChatEvent && e.message.toLowerCase().contains(q);
      final inName = e.user?.displayName.toLowerCase().contains(q) ?? false;
      if (!inText && !inName) return false;
    }
    switch (_lens) {
      case 'questions':
        return e is ChatEvent && _question.hasMatch(e.message.trim());
      case 'first':
        return e is ChatEvent && (e.firstMessage || state.stats.firstTimers.contains(_key(e)));
      case 'mods':
        return e is ChatEvent && (e.sender.isModerator || e.sender.isSubscriber || e.sender.isOwner);
      case 'support':
        return e is GiftEvent || e is SubscribeEvent || e is RaidEvent;
      case 'flagged':
        return e is ChatEvent && e.flaggedTerm != null;
      case 'debug':
        return true;
    }
    return switch (e.type) {
      LiveEventType.join => state.showJoins,
      LiveEventType.like => state.showLikes,
      LiveEventType.viewerCount || LiveEventType.raw => false,
      _ => true,
    };
  }

  static String _key(ChatEvent e) => e.platform == PlatformId.tiktok ? e.sender.id : '${e.platform.name}:${e.sender.id}';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final items = state.feed.where((e) => _keep(e, state)).toList();
    final connected = state.connectedPlatforms;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [LD.bg2, LD.bg], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(children: [
                if (Navigator.of(context).canPop())
                  IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.arrow_back_rounded)),
                const Text('💬', style: TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                const Expanded(child: GradientText('Live chat', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900))),
                if (state.stats.viewers > 0) Pill('👀 ${state.stats.viewers}', color: LD.cyan),
                const SimulateMenu(),
                IconButton(tooltip: 'Clear', onPressed: state.clearFeed, icon: const Icon(Icons.delete_sweep_rounded)),
              ]),
            ),
            if (state.onStream != null) _onStreamBar(state),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Row(children: [
                _platformChip(null, 'All', LD.neon),
                for (final p in PlatformId.values)
                  _platformChip(p, '${p.label}${connected.contains(p) ? ' ●' : ''}', platformColor(p)),
              ]),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: Row(children: [
                for (final l in _lenses)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text(l.$2), selected: _lens == l.$1, onSelected: (_) => setState(() => _lens = l.$1)),
                  ),
                FilterChip(label: const Text('Joins'), selected: state.showJoins, onSelected: (v) => state.showJoins = v),
                const SizedBox(width: 6),
                FilterChip(label: const Text('Likes'), selected: state.showLikes, onSelected: (v) => state.showLikes = v),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: TextField(
                decoration: const InputDecoration(isDense: true, hintText: 'Search chat or names', prefixIcon: Icon(Icons.search_rounded)),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        LeafLogo(size: 90),
                        SizedBox(height: 14),
                        Text('Waiting for your LIVE…', style: TextStyle(color: LD.muted, fontSize: 16)),
                        Text('Connect TikTok, Twitch, YouTube, Kick or Velora in Settings', style: TextStyle(color: LD.muted, fontSize: 12)),
                      ]),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      itemCount: items.length,
                      itemBuilder: (_, i) => EventTile(event: items[i], onShow: state.showOnStream),
                    ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _platformChip(PlatformId? p, String label, Color color) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
          avatar: p == null ? null : CircleAvatar(radius: 6, backgroundColor: color),
          label: Text(label),
          selected: _platform == p,
          selectedColor: color.withValues(alpha: .25),
          onSelected: (_) => setState(() => _platform = p),
        ),
      );

  Widget _onStreamBar(AppState state) {
    final c = state.onStream!;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: LD.gold.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LD.gold.withValues(alpha: .7)),
      ),
      child: Row(children: [
        const Text('📌 ON STREAM  ', style: TextStyle(color: LD.gold, fontWeight: FontWeight.w900, fontSize: 12)),
        Expanded(child: Text('${c.sender.displayName}: ${c.message}', maxLines: 1, overflow: TextOverflow.ellipsis)),
        TextButton(onPressed: state.clearOnStream, child: const Text('Take down')),
      ]),
    );
  }
}

class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, this.onShow});
  final LiveEvent event;
  final void Function(ChatEvent c)? onShow;

  static (String, Color) style(LiveEventType t) => switch (t) {
        LiveEventType.chat => ('💬', LD.cyan),
        LiveEventType.gift => ('🎁', LD.pink),
        LiveEventType.like => ('❤️', LD.red),
        LiveEventType.follow => ('➕', LD.neon),
        LiveEventType.share => ('🔁', LD.lime),
        LiveEventType.join => ('👋', LD.muted),
        LiveEventType.subscribe => ('⭐', LD.gold),
        LiveEventType.raid => ('🚀', LD.purple),
        LiveEventType.streamEnd => ('⏹️', LD.red),
        LiveEventType.roomInfo => ('📡', LD.neon),
        LiveEventType.viewerCount => ('👀', LD.cyan),
        LiveEventType.raw => ('🧩', LD.muted),
      };

  @override
  Widget build(BuildContext context) {
    final e = event;
    final (emoji, color) = style(e.type);
    final chat = e is ChatEvent ? e : null;
    final flagged = chat?.flaggedTerm != null;
    final deleted = chat?.deleted ?? false;
    final pc = platformColor(e.platform);
    final accent = flagged ? LD.red : (e is ChatEvent ? pc : color);
    final time = TimeOfDay.fromDateTime(e.timestamp).format(context);
    final big = e is GiftEvent || e is SubscribeEvent || e is RaidEvent;
    final userColor = _parseColor(e.user?.color);

    final body = Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: flagged
            ? LD.red.withValues(alpha: .12)
            : big
                ? color.withValues(alpha: .12)
                : LD.surface,
        borderRadius: BorderRadius.circular(16),
        border: big
            ? Border.all(color: color.withValues(alpha: .7), width: 1.5)
            : Border(left: BorderSide(color: accent, width: 4)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(clipBehavior: Clip.none, children: [
          e.user != null
              ? Avatar(url: e.user!.avatarUrl, size: 38, ring: pc, fallback: (e.user!.displayName.isEmpty ? '?' : e.user!.displayName[0].toUpperCase()))
              : Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withValues(alpha: .15)),
                  child: Text(emoji),
                ),
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: LD.bg, shape: BoxShape.circle, border: Border.all(color: pc, width: 1.5)),
              child: Text(e.platform.emoji, style: const TextStyle(fontSize: 9)),
            ),
          ),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (e.user != null)
                Flexible(
                  child: Text(e.user!.displayName,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w800, color: userColor ?? accent)),
                ),
              if (e.user?.isOwner ?? false) ...[const SizedBox(width: 6), const Pill('host', color: LD.gold)],
              if ((e.user?.isModerator ?? false) && !(e.user?.isOwner ?? false)) ...[const SizedBox(width: 6), const Pill('mod', color: LD.neon)],
              if (e.user?.isSubscriber ?? false) ...[const SizedBox(width: 6), const Pill('sub', color: LD.purple)],
              if (chat?.firstMessage ?? false) ...[const SizedBox(width: 6), const Pill('first!', color: LD.cyan)],
              const Spacer(),
              Text(time, style: const TextStyle(color: LD.muted, fontSize: 11)),
            ]),
            const SizedBox(height: 2),
            Text(
              switch (e) {
                ChatEvent c => deleted ? '(message removed)' : c.message,
                GiftEvent g => g.amountText != null
                    ? '$emoji sent ${g.giftName}  •  ${g.amountText}${g.message != null ? '\n"${g.message}"' : ''}'
                    : '$emoji sent ${g.giftName} x${g.repeatCount}  •  🪙 ${g.totalCoins}${g.isFinal ? '' : ' …'}',
                _ => '$emoji ${e.summary.replaceFirst(e.user?.displayName ?? '\u0000', '').trim()}',
              },
              style: TextStyle(
                fontSize: 15,
                color: deleted ? LD.muted : null,
                fontStyle: deleted ? FontStyle.italic : null,
                fontWeight: big ? FontWeight.w700 : null,
              ),
            ),
            if (flagged) Text('Blocked word: "${chat!.flaggedTerm}"', style: const TextStyle(color: LD.red, fontSize: 12)),
          ]),
        ),
        if (chat != null && onShow != null && !deleted)
          IconButton(
            tooltip: 'Show on stream',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.push_pin_outlined, size: 20, color: LD.gold),
            onPressed: () => onShow!(chat),
          ),
      ]),
    );
    return chat != null && onShow != null ? GestureDetector(onDoubleTap: () => onShow!(chat), child: body) : body;
  }

  static Color? _parseColor(String? hex) {
    if (hex == null || !hex.startsWith('#') || hex.length != 7) return null;
    final v = int.tryParse(hex.substring(1), radix: 16);
    return v == null ? null : Color(0xFF000000 | v);
  }
}
