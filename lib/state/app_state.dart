import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' show InAppBrowser, WebUri;
import 'package:path_provider/path_provider.dart';

import '../core/app_mode.dart';
import '../mobile/mobile_controller.dart';
import '../automation/automation_engine.dart';
import '../automation/rule.dart';
import '../automation/test_events.dart';
import '../core/app_paths.dart';
import '../core/app_log.dart';
import '../core/live_event.dart';
import '../core/platform_connector.dart';
import '../core/platform_registry.dart';
import '../features/chatleaf/chatleaf_bridge.dart';
import '../features/community.dart';
import '../features/studio/input_triggers.dart';
import '../features/studio/key_sender.dart';
import '../ui/widgets/wheel_spin_dialog.dart';
import '../features/studio/media_library.dart';
import '../features/studio/obs_client.dart';
import '../features/studio/studio_models.dart';
import '../features/studio/tips_client.dart';
import '../features/studio/vtube_client.dart';
import '../features/overlay/overlay_server.dart';
import '../features/sound/sound_service.dart';
import '../features/tts/tts_service.dart';
import '../moderation/word_filter.dart';
import '../platforms/tiktok/web/web_env.dart';
import '../platforms/common/platform_auth.dart';
import '../platforms/velora/velora_auth.dart';
import 'settings_store.dart';

class SessionStats {
  /// Current viewers per platform; [viewers] is the total across platforms.
  final Map<PlatformId, int> viewersBy = {};
  final Map<PlatformId, int> peakBy = {};
  int get viewers => viewersBy.values.fold(0, (a, b) => a + b);
  int peakViewers = 0;
  final Map<PlatformId, int> chatsBy = {};
  final List<LiveEvent> support = [];
  final Map<String, ({String name, PlatformId platform, int count})> chatters = {};
  final Set<String> firstTimers = {};
  int totalLikes = 0;
  int coins = 0;
  int gifts = 0;
  int follows = 0;
  int shares = 0;
  int chats = 0;
  int flagged = 0;
  int joins = 0;
  DateTime? liveSince;
  int subs = 0;
  int superfans = 0;
  ({String name, String? avatar, String gift, int coins})? topGift;
  ({String name, String? avatar, String gift, int count})? topStreak;
  final Map<String, ({String name, String? avatar, String detail})> last = {};
  final List<String> followerNames = [];
  final Map<String, ({String name, String? avatar, int coins})> gifters = {};
  DateTime started = DateTime.now();

  List<({String name, String? avatar, int coins})> get leaderboard =>
      (gifters.values.toList()..sort((a, b) => b.coins.compareTo(a.coins))).take(10).toList();
}

/// App-wide state: connectors → moderation → points → automations → UI/overlays.
class AppState extends ChangeNotifier implements ActionSink {
  AppState(this.store) {
    VeloraAuth.store = store;
    PlatformAuth.store = store;
    engine.rules = store.rules ?? Rule.templates();
    if (!store.soundsV2) {
      final up = Rule.upgradeSaved(engine.rules);
      if (up != null) {
        engine.rules = up;
        store.rules = up;
      }
      store.soundsV2 = true;
    }
    engine.sink = this;
    _loadEngineState();
    engine.enrich = (e) => {
          if (e.user != null) 'points': '${viewers.pointsOf(ViewerBook.keyOf(e.platform, e.user!.id))}',
          'viewers': '${stats.viewers}',
        };
    filter.terms = store.blockedTerms;
    goals = Goal.dedupe(store.goals ?? Goal.defaults());
    tts.settings = store.tts;
    sound
      ..volume = store.soundVolume
      ..enabled = store.soundEnabled;
    viewers
      ..settings = store.points
      ..load(store.viewers);
    overlay.snapshot = _overlaySnapshot;
    _loadStudio();
    overlay.chatleaf = ChatLeafBridge(
      states: () => [for (final id in PlatformId.values) _chatleafState(id)],
      connect: connect,
      disconnect: disconnect,
      onShow: (m, secs) => overlay.broadcast({
        'type': 'spotlight',
        'name': m['name'],
        'text': m['text'],
        'avatar': m['avatar'],
        'platform': m['platform'],
        'seconds': secs,
      }),
      onClear: () => overlay.broadcast({'type': 'spotlight-clear'}),
      onOpenSettings: requestSettings,
      send: sendChat,
      mod: moderate,
      control: (action, soundId) {
        switch (action) {
          case 'test':
            testOverlayAlert();
          case 'clear':
            clearOnStream();
            overlay.chatleaf?.publish({'kind': 'clear'});
          case 'sound':
            if (soundId != null) unawaited(sound.play(soundId));
        }
      },
      runAction: (name, args) => engine.runByName(name, extra: args),
      actionNames: () => [for (final r in engine.rules) if (r.enabled) r.name],
      sounds: () => [
        for (final s in SoundService.library) {'id': s.id, 'name': s.label, 'emoji': s.emoji},
      ],
    );
    _activitySub = engine.activity.listen((a) {
      activity.addFirst(a);
      while (activity.length > 200) {
        activity.removeLast();
      }
      notifyListeners();
    });
  }

  final SettingsStore store;
  final AutomationEngine engine = AutomationEngine();
  final WordFilter filter = WordFilter();
  final TtsService tts = TtsService();
  final SoundService sound = SoundService();
  final OverlayServer overlay = OverlayServer();
  final ViewerBook viewers = ViewerBook();
  final Giveaway giveaway = Giveaway();
  List<Goal> goals = [];

  final Map<PlatformId, PlatformConnector> _connectors = {};
  final Map<PlatformId, ConnectionStatus> statuses = {};
  final List<StreamSubscription<dynamic>> _subs = [];
  StreamSubscription<ActivityEntry>? _activitySub;
  Timer? _ticker;
  Timer? _overlayDebounce;

  final ListQueue<LiveEvent> feed = ListQueue();
  final ListQueue<ActivityEntry> activity = ListQueue();
  SessionStats stats = SessionStats();
  static const _feedLimit = 500;

  /// Mobile mode (Android / iPhone only). Null on the PC.
  MobileController? mobile;

  Future<void> init() async {
    await tts.init();
    await SoundService.scanCustom();
    if (AppMode.isMobile) {
      // Phones: no overlays, ChatLeaf, hotkeys, MIDI or tip services.
      _ticker = Timer.periodic(const Duration(seconds: 20), (_) => _tick());
      mobile = MobileController(this);
      await mobile!.start();
      notifyListeners();
      return;
    }
    if (store.overlaysEnabled) {
      await overlay.start();
      AppLog.i('overlays: ${overlay.running ? 'on port ${overlay.port}' : overlay.error}');
      PlatformAuth.port = overlay.port;
    }
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) => _tick());
    refreshHotkeys();
    if (midiEnabled) midi.start();
    if (streamElementsJwt.isNotEmpty || streamlabsToken.isNotEmpty) {
      tips.start(streamElementsJwt: streamElementsJwt, streamlabsToken: streamlabsToken);
    }
    // Reconnect platforms other than TikTok automatically (they need no window).
    Future<void>.delayed(const Duration(seconds: 2), () async {
      for (final name in store.autoConnect) {
        final id = PlatformId.values.asNameMap()[name];
        if (id == null || id == PlatformId.tiktok) continue;
        final ch = store.channelFor(name);
        if (ch.isNotEmpty) await connect(id, ch);
      }
    });
    notifyListeners();
  }

  // ------------------------------------------------------------ navigation
  final StreamController<void> _openSettings = StreamController<void>.broadcast();

  /// Asks the app to show Settings → Accounts & connections (Home, ChatLeaf).
  Stream<void> get settingsRequests => _openSettings.stream;
  void requestSettings() => _openSettings.add(null);

  // ------------------------------------------------------------ account
  TikTokAccount? get account => store.account;
  void signedIn(TikTokAccount a) {
    store.account = a;
    store.lastChannel = a.username;
    notifyListeners();
  }

  Future<void> signOut() async {
    store.account = null;
    try {
      await (await WebEnv.cookies()).deleteAllCookies();
    } catch (_) {}
    notifyListeners();
  }

  // --------------------------------------------------------- connection
  ConnectionStatus statusOf(PlatformId id) => statuses[id] ?? ConnectionStatus.disconnected;
  bool get isLive => statuses.values.any((s) => s.phase == ConnectionPhase.connected);
  bool get anyActive => statuses.values.any((s) => s.isActive);
  List<PlatformId> get connectedPlatforms =>
      [for (final e in statuses.entries) if (e.value.phase == ConnectionPhase.connected) e.key];

  Future<void> connect(PlatformId id, String channel) async {
    final desc = PlatformRegistry.of(id);
    if (!desc.available) return;
    if (mobile != null) {
      // Mobile mode: one platform at a time.
      for (final other in PlatformId.values) {
        if (other != id && statusOf(other).isActive) await disconnect(other);
      }
      mobile!.prefs.platform = id;
    }
    final connector = _connectors[id] ??= _attach(desc.create());
    final clean = id == PlatformId.tiktok ? channel.trim().replaceFirst('@', '') : channel.trim();
    store.setChannel(id.name, clean);
    store.autoConnect = {...store.autoConnect, id.name}.toList();
    AppLog.i('connect: ${id.name} "$clean"${id == PlatformId.tiktok ? ' via ${store.transport}' : ''}');
    if (!anyActive) {
      stats = SessionStats()..liveSince = DateTime.now();
      engine.resetSession();
    }
    try {
      await connector.connect(ConnectorConfig(
        channel: channel,
        secrets: store.secrets,
        options: {'transport': store.transport},
      ));
    } catch (e) {
      statuses[id] = ConnectionStatus(ConnectionPhase.error, message: _clean(e));
      notifyListeners();
    }
  }

  Future<void> disconnect(PlatformId id) async {
    store.autoConnect = store.autoConnect.where((p) => p != id.name).toList();
    await _connectors[id]?.disconnect();
    overlay.chatleaf?.status(_chatleafState(id));
  }

  /// One platform's status in the shape the ChatLeaf panel expects.
  Map<String, dynamic> _chatleafState(PlatformId id) {
    final s = statusOf(id);
    final v = stats.viewersBy[id];
    return {
      'platform': id.name,
      'channel': store.channelFor(id.name),
      'state': ChatLeafBridge.stateName(s),
      if (s.message != null && s.message!.isNotEmpty) 'detail': s.message,
      if (id == PlatformId.tiktok && account != null) 'account': account!.username,
      if (id == PlatformId.velora && VeloraAuth.account != null) 'account': VeloraAuth.account!.username,
      if (PlatformAuth.token(id) != null) 'account': PlatformAuth.token(id)!.userName,
      'canSend': _connectors[id]?.canSendChat ?? false,
      'canLogin': false,
      'viewers': v ?? 0,
      'hasViewers': v != null,
    };
  }

  /// Mod buttons from ChatLeaf / the dock.
  Future<void> moderate(PlatformId id, String action, {int duration = 600, String userId = '', String userName = '', String messageId = ''}) async {
    final c = _connectors[id];
    if (c == null || !statusOf(id).isActive) throw StateError('${id.label} is not connected');
    await c.moderate(action, duration: duration, userId: userId, userName: userName, messageId: messageId);
    AppLog.i('mod: ${id.name} $action $userName');
  }

  /// After a Twitch / Kick / YouTube sign-in or sign-out.
  void platformAuthChanged(PlatformId id) {
    overlay.chatleaf?.status(_chatleafState(id));
    notifyListeners();
  }

  /// Sends a chat message on a platform that supports it (needs sign-in).
  Future<void> sendChat(PlatformId id, String text) async {
    final c = _connectors[id];
    if (c == null || !statusOf(id).isActive) throw StateError('${id.label} is not connected');
    if (!c.canSendChat) throw StateError('Sign in to ${id.label} in Settings to send chat');
    await c.sendChat(text);
  }

  // ------------------------------------------------------------- Velora
  VeloraAccount? get veloraAccount => VeloraAuth.account;

  /// After "Sign in with Velora": reconnect so alerts + sending turn on.
  Future<void> veloraSignedIn(VeloraAccount a) async {
    final ch = store.channelFor(PlatformId.velora.name);
    if (ch.isEmpty) store.setChannel(PlatformId.velora.name, a.username);
    notifyListeners();
    if (statusOf(PlatformId.velora).isActive || ch.isEmpty) {
      await connect(PlatformId.velora, ch.isEmpty ? a.username : ch);
    }
  }

  Future<void> veloraSignOut() async {
    VeloraAuth.signOut();
    notifyListeners();
    if (statusOf(PlatformId.velora).isActive) {
      await connect(PlatformId.velora, store.channelFor(PlatformId.velora.name));
    }
  }

  /// Link for the ChatLeaf panel; paste it into OBS → Docks → Custom Browser Docks.
  String get chatleafUrl => 'http://127.0.0.1:${overlay.port}/chatleaf/';

  /// The channel Leafious will use for [id] (TikTok: your signed-in account), or null.
  String? channelLabel(PlatformId id) {
    if (id == PlatformId.tiktok) {
      final ch = account?.username ?? store.lastChannel;
      return ch.isEmpty ? null : ch;
    }
    final ch = store.channelFor(id.name);
    if (ch.isNotEmpty) return ch;
    if (id == PlatformId.velora) return VeloraAuth.account?.username;
    return null;
  }

  bool channelReady(PlatformId id) => channelLabel(id) != null;

  /// Connects saved platforms (or just [only]).
  Future<void> connectSaved({PlatformId? only}) async {
    for (final id in only == null ? PlatformId.values : [only]) {
      if (statusOf(id).isActive) continue;
      final ch = channelLabel(id);
      if (ch != null) await connect(id, ch);
    }
  }

  /// "Go live everywhere": every platform that has a channel set up.
  Future<void> connectAll() => connectSaved();

  Future<void> disconnectAll() async {
    for (final id in PlatformId.values) {
      if (statusOf(id).isActive) await disconnect(id);
    }
  }

  static String _clean(Object e) {
    final s = '$e';
    return s.replaceFirst(RegExp(r'^(Bad state|Invalid argument\(s\)|Exception): '), '');
  }

  PlatformConnector _attach(PlatformConnector c) {
    _subs.add(c.status.listen((s) {
      statuses[c.platform] = s;
      AppLog.i('status: ${c.platform.name} ${s.phase.name} ${s.message ?? ''}');
      overlay.chatleaf?.status(_chatleafState(c.platform));
      if (s.phase == ConnectionPhase.connected) engine.tick();
      notifyListeners();
    }));
    _subs.add(c.events.listen(_onEvent));
    return c;
  }

  // ------------------------------------------------------------- events
  final Set<String> _seenIds = {};

  void _onEvent(LiveEvent e) {
    if (e is MessageDeletedEvent) {
      for (final f in feed) {
        if (f is ChatEvent && f.platform == e.platform && f.id == e.messageId) f.deleted = true;
      }
      overlay.chatleaf?.event(e);
      notifyListeners();
      return;
    }
    if (e is ChatEvent && e.id != null && e.id!.isNotEmpty) {
      if (!_seenIds.add('${e.platform.name}:${e.id}')) return; // duplicate
      if (_seenIds.length > 5000) _seenIds.clear();
    }
    switch (e) {
      case final ChatEvent c:
        stats.chats++;
        stats.chatsBy.update(c.platform, (v) => v + 1, ifAbsent: () => 1);
        final key = ViewerBook.keyOf(c.platform, c.sender.id);
        final prevChat = stats.chatters[key];
        stats.chatters[key] = (name: c.sender.displayName, platform: c.platform, count: (prevChat?.count ?? 0) + 1);
        if (c.firstMessage || (viewers.byId[key] == null && !c.sender.isOwner)) stats.firstTimers.add(key);
        stats.last['chatter'] = (name: c.sender.displayName, avatar: c.sender.avatarUrl, detail: c.message);
        final hit = filter.check(c);
        if (hit != null) {
          c.flaggedTerm = hit;
          stats.flagged++;
        }
        if (giveaway.consider(c)) notifyListeners();
        if (quotesEnabled && c.message.trim().toLowerCase().startsWith('!quote')) _quoteCommand(c);
        _readChat(c);
        if (hit == null) {
          overlay.broadcast({
            'type': 'chat',
            'name': c.sender.displayName,
            'text': c.message,
            'avatar': c.sender.avatarUrl,
            'platform': c.platform.name,
          });
        }
      case final GiftEvent g:
        if (g.isFinal) {
          stats.gifts++;
          stats.coins += g.totalCoins;
          final prev = stats.gifters[ViewerBook.keyOf(g.platform, g.sender.id)];
          stats.support.add(g);
          stats.gifters[ViewerBook.keyOf(g.platform, g.sender.id)] =
              (name: g.sender.displayName, avatar: g.sender.avatarUrl, coins: (prev?.coins ?? 0) + g.totalCoins);
          final name = g.sender.displayName, av = g.sender.avatarUrl;
          if (stats.topGift == null || g.totalCoins > stats.topGift!.coins) {
            stats.topGift = (name: name, avatar: av, gift: g.repeatCount > 1 ? '${g.repeatCount}× ${g.giftName}' : g.giftName, coins: g.totalCoins);
          }
          if (g.repeatCount > 1 && (stats.topStreak == null || g.repeatCount > stats.topStreak!.count)) {
            stats.topStreak = (name: name, avatar: av, gift: g.giftName, count: g.repeatCount);
          }
          stats.last['gifter'] = (name: name, avatar: av, detail: g.amountText ?? '${g.repeatCount}× ${g.giftName}');
          overlay.broadcast({
            'type': 'gift',
            'name': name,
            'avatar': av,
            'gift': g.giftName,
            'coins': g.totalCoins,
            'count': g.repeatCount,
            'platform': g.platform.name,
          });
          if (subathon.perCoin > 0) _subathonAdd(subathon.perCoin * g.totalCoins.clamp(1, 1 << 30));
        }
      case final LikeEvent l:
        if (l.totalLikes > stats.totalLikes) stats.totalLikes = l.totalLikes;
      case final FollowEvent f:
        stats.follows++;
        stats.last['follower'] = (name: f.sender.displayName, avatar: f.sender.avatarUrl, detail: f.platform.label);
        if (stats.followerNames.length < 500) stats.followerNames.add(f.sender.displayName);
        if (subathon.perFollow > 0) _subathonAdd(subathon.perFollow);
      case final SubscribeEvent sub:
        stats.support.add(e);
        stats.subs++;
        if ((sub.label ?? '').toLowerCase().contains('superfan')) stats.superfans++;
        stats.last['sub'] = (name: sub.sender.displayName, avatar: sub.sender.avatarUrl, detail: sub.label ?? 'subscribed');
        if (subathon.perSub > 0) _subathonAdd(subathon.perSub);
      case RaidEvent():
        stats.support.add(e);
      case ShareEvent():
        stats.shares++;
        if (subathon.perShare > 0) _subathonAdd(subathon.perShare);
      case JoinEvent():
        stats.joins++;
      case final ViewerCountEvent v:
        stats.viewersBy[v.platform] = v.viewers;
        stats.peakBy.update(v.platform, (p) => p > v.viewers ? p : v.viewers, ifAbsent: () => v.viewers);
        if (stats.viewers > stats.peakViewers) stats.peakViewers = stats.viewers;
      default:
        break;
    }

    viewers.record(e);
    _currentEvent = e;
    try {
      engine.handle(e);
    } finally {
      _currentEvent = null;
    }
    mobile?.onEvent(e);
    overlay.chatleaf?.event(e);

    if (e is GiftEvent && feed.isNotEmpty) {
      final top = feed.first;
      if (top is GiftEvent && top.sender.id == e.sender.id && top.giftId == e.giftId && !top.isFinal) {
        feed.removeFirst();
      }
    }
    feed.addFirst(e);
    while (feed.length > _feedLimit) {
      feed.removeLast();
    }
    _scheduleOverlayRefresh();
    _notifySoon();
  }

  /// Busy streams send hundreds of likes/joins a second. Redrawing the whole
  /// app for each one made chat and stats stutter; redraw at most 5× a second.
  Timer? _notifyTimer;
  void _notifySoon() {
    if (_notifyTimer != null) return;
    _notifyTimer = Timer(const Duration(milliseconds: 200), () {
      _notifyTimer = null;
      notifyListeners();
    });
  }

  void _readChat(ChatEvent c) {
    final s = tts.settings;
    if (!s.enabled || !s.readChat || c.flaggedTerm != null) return;
    if (s.skipCommands && c.message.trim().startsWith('!')) return;
    if (s.followersOnly && !c.sender.isFollower) return;
    final m = mobile;
    if (m != null) {
      if (!m.readChat) return; // battery saver
      final named = c.sender.username.isNotEmpty && c.sender.displayName.trim().isNotEmpty;
      m.say(named ? AutomationEngine.render(s.chatTemplate, c.templateVars) : c.message);
      return;
    }
    if (c.sender.username.isEmpty || c.sender.displayName.trim().isEmpty) {
      tts.say(c.message); // no name known: just read the message
    } else {
      tts.say(AutomationEngine.render(s.chatTemplate, c.templateVars));
    }
  }

  void _tick() {
    AppLog.i('heartbeat ${isLive ? '(live)' : ''}');
    if (isLive) engine.tick();
    if (viewers.dirty) {
      viewers.dirty = false;
      store.viewers = viewers.toJson();
    }
    if (subathon.running) store.writeJson('studio.subathon', subathon.toJson());
  }

  // ----------------------------------------------------- action sink
  /// The event an action is running for (smart voice priority on phones).
  LiveEvent? _currentEvent;

  @override
  void speak(String text) {
    final m = mobile;
    if (m != null) {
      m.say(text, priority: m.priorityOf(_currentEvent));
      return;
    }
    tts.say(text);
  }

  @override
  void playSound(String soundId) {
    if (mobile != null && !mobile!.canTalk()) return;
    unawaited(sound.play(soundId));
  }

  @override
  void overlayAlert(String text, {LiveEvent? event, String? sound}) {
    // No overlay open in OBS / LIVE Studio? Show it inside Leafious instead,
    // so alerts never seem to vanish.
    if (overlay.viewers == 0) engine.popUp(text);
    overlay.broadcast({
      'type': 'alert',
      'text': text,
      'avatar': event?.user?.avatarUrl,
      'sound': sound,
      if (event != null) 'platform': event.platform.name,
    });
  }

  @override
  void addPoints(LiveUser user, int amount, PlatformId platform) {
    viewers.addPoints(user, amount, platform);
    overlay.broadcast({'type': 'points', 'name': user.displayName, 'avatar': user.avatarUrl, 'amount': amount});
  }

  // ======================================================== studio features
  final ObsClient obs = ObsClient();
  final VTubeClient vtube = VTubeClient();
  final Subathon subathon = Subathon();
  List<Wheel> wheels = [];
  final Map<String, int> goalBonus = {};
  late final HotkeyWatcher hotkeys = HotkeyWatcher((combo) {
    AppLog.i('hotkey: $combo');
    engine.fireHotkey(combo);
  });
  late final MidiWatcher midi = MidiWatcher((note, vel) {
    engine.fireMidi(note);
    notifyListeners();
  });
  // ---------------------------------------------- tips (SE / Streamlabs)
  final Map<String, String> tipStatus = {};
  late final TipsClient tips = TipsClient(_onTip, (source, status) {
    tipStatus[source] = status;
    notifyListeners();
  });
  String get streamElementsJwt => '${store.readJson('studio.seJwt') ?? ''}';
  String get streamlabsToken => '${store.readJson('studio.slToken') ?? ''}';

  void saveTipTokens(String seJwt, String slToken) {
    store.writeJson('studio.seJwt', seJwt.trim());
    store.writeJson('studio.slToken', slToken.trim());
    tipStatus.clear();
    tips.start(streamElementsJwt: seJwt, streamlabsToken: slToken);
    notifyListeners();
  }

  void _onTip(Tip t) {
    AppLog.i('tip: ${t.source} ${t.amountText}');
    stats.last['gifter'] = (name: t.name, avatar: null, detail: '${t.amountText} tip');
    overlayAlert('💵 ${t.name} tipped ${t.amountText}${t.message.isEmpty ? '' : ': ${t.message}'}');
    engine.fireTip(name: t.name, amount: t.amount, amountText: t.amountText, message: t.message, source: t.source);
    _scheduleOverlayRefresh();
    notifyListeners();
  }

  bool get midiEnabled => store.readJson('studio.midi') == true;
  set midiEnabled(bool v) {
    store.writeJson('studio.midi', v);
    if (v) {
      midi.start();
    } else {
      midi.dispose();
    }
    notifyListeners();
  }

  /// Watches the hotkeys that actions use (call after rules change).
  void refreshHotkeys() => hotkeys.watch([
        for (final r in engine.rules)
          if (r.enabled && r.trigger.type == TriggerType.hotkey && r.trigger.text.trim().isNotEmpty) r.trigger.text,
      ]);

  void _loadStudio() {
    final o = store.readJson('studio.obs');
    if (o is Map) {
      obs.host = '${o['host'] ?? obs.host}';
      obs.port = (o['port'] as num?)?.toInt() ?? obs.port;
      obs.password = '${o['password'] ?? ''}';
    }
    final v = store.readJson('studio.vtube');
    if (v is Map) {
      vtube.port = (v['port'] as num?)?.toInt() ?? vtube.port;
      vtube.token = '${v['token'] ?? ''}';
    }
    vtube.onToken = (t) => store.writeJson('studio.vtube', {'port': vtube.port, 'token': t});
    final w = store.readJson('studio.wheels');
    wheels = w is List
        ? [for (final x in w) if (x is Map) Wheel.fromJson(x.cast<String, dynamic>())]
        : [Wheel.starter()];
    final sub = store.readJson('studio.subathon');
    if (sub is Map) subathon.load(sub.cast<String, dynamic>());
  }

  void saveObs(String host, int port, String password) {
    obs
      ..host = host.trim().isEmpty ? '127.0.0.1' : host.trim()
      ..port = port
      ..password = password;
    store.writeJson('studio.obs', {'host': obs.host, 'port': obs.port, 'password': obs.password});
    unawaited(obs.close());
    notifyListeners();
  }

  void saveVtubePort(int port) {
    vtube.port = port;
    store.writeJson('studio.vtube', {'port': port, 'token': vtube.token});
    unawaited(vtube.close());
  }

  void saveWheels() {
    store.writeJson('studio.wheels', [for (final w in wheels) w.toJson()]);
    notifyListeners();
  }

  void saveSubathon() {
    store.writeJson('studio.subathon', subathon.toJson());
    overlay.broadcast(subathon.overlay());
    notifyListeners();
  }

  void _subathonAdd(int seconds) {
    if (seconds == 0) return;
    subathon.add(seconds);
    overlay.broadcast(subathon.overlay(added: seconds));
  }

  // ------------------------------------------------ 0.10 action steps
  /// Counters and variables survive a restart (saved a moment after changing).
  void _loadEngineState() {
    final c = store.readJson('engine.counters');
    if (c is Map) {
      for (final e in c.entries) {
        final v = e.value;
        if (v is num) engine.counters['${e.key}'] = v.toInt();
      }
    }
    final v = store.readJson('engine.variables');
    if (v is Map) {
      for (final e in v.entries) {
        engine.variables['${e.key}'] = '${e.value}';
      }
    }
  }

  Timer? _engineSave;
  @override
  void engineStateChanged() {
    _engineSave?.cancel();
    _engineSave = Timer(const Duration(milliseconds: 800), () {
      store.writeJson('engine.counters', Map<String, int>.from(engine.counters));
      store.writeJson('engine.variables', Map<String, String>.from(engine.variables));
      store.rules = engine.rules; // "Turn an action on / off" steps
      notifyListeners();
    });
  }

  /// Redraws screens (e.g. after files were uploaded).
  void refreshUi() => notifyListeners();

  /// Clears one counter / variable, or all of them.
  void resetEngineValue({String? counter, String? variable, bool all = false}) {
    if (all) {
      engine.counters.clear();
      engine.variables.clear();
    }
    if (counter != null) engine.counters.remove(counter);
    if (variable != null) engine.variables.remove(variable);
    engineStateChanged();
  }

  @override
  void overlayAlertWith(String text, {LiveEvent? event, String image = '', String sound = '', int seconds = 5}) {
    if (overlay.viewers == 0) engine.popUp(text);
    overlay.broadcast({
      'type': 'alert',
      'text': text,
      'avatar': event?.user?.avatarUrl,
      if (image.isNotEmpty) 'image': '/media/${Uri.encodeComponent(image)}',
      if (image.isNotEmpty) 'imageKind': MediaLibrary.isVideo(image) ? 'video' : 'image',
      'duration': seconds.clamp(2, 60) * 1000,
      if (event != null) 'platform': event.platform.name,
    });
  }

  @override
  Future<String?> obsText(String source, String text) => _obsTry(() => obs.setText(source, text));
  @override
  Future<String?> obsFilter(String source, String filter, int mode) => _obsTry(() => obs.setFilter(source, filter, mode));
  @override
  Future<String?> obsMute(String input, int mode) => _obsTry(() => obs.setMute(input, mode));
  @override
  Future<String?> obsOutput(String what, int mode) => _obsTry(() => obs.output(what, mode));

  Future<String?> _obsTry(Future<void> Function() f) async {
    try {
      await f();
      return null;
    } catch (e) {
      return 'OBS: ${_clean(e)}';
    }
  }

  @override
  Future<String?> moderateViewer(String action, int seconds, LiveEvent? event) async {
    final u = event?.user;
    if (event == null || u == null) return 'No viewer to ${action == 'delete' ? 'delete a message from' : action}';
    if (u.isOwner) return 'Skipped: that\'s you';
    try {
      await moderate(event.platform, action,
          duration: seconds <= 0 ? 600 : seconds,
          userId: u.id,
          userName: u.username,
          messageId: event is ChatEvent ? (event.id ?? '') : '');
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  @override
  Future<String?> pressKeys(String combo) => KeySender.press(combo);

  @override
  Future<String?> openUrl(String target) async {
    final t = target.trim();
    if (t.isEmpty) return 'Nothing to open';
    try {
      final uri = Uri.tryParse(t);
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
        if (Platform.isWindows) {
          await Process.start('rundll32', ['url.dll,FileProtocolHandler', uri.toString()]);
        } else {
          await InAppBrowser.openWithSystemBrowser(url: WebUri(uri.toString()));
        }
        return null;
      }
      if (!Platform.isWindows) return 'Opening programs works on Windows only';
      if (!File(t).existsSync()) return 'Can\'t find $t';
      await Process.start(t, const [], mode: ProcessStartMode.detached, workingDirectory: File(t).parent.path);
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  /// Text files for OBS text sources etc. A plain name goes in
  /// %LOCALAPPDATA%\Leafious\Text files.
  @override
  Future<String?> writeFile(String file, String text, {bool append = false}) async {
    try {
      final name = file.trim().isEmpty ? 'leafious.txt' : file.trim();
      final full = File(name).isAbsolute ? name : '${await textFolder()}${Platform.pathSeparator}$name';
      final f = File(full);
      await f.parent.create(recursive: true);
      await f.writeAsString(append ? '$text\n' : text, mode: append ? FileMode.append : FileMode.write);
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  static Future<String> textFolder() async {
    final sep = Platform.pathSeparator;
    final base = Platform.isWindows
        ? '${Platform.environment['LOCALAPPDATA'] ?? (await getApplicationSupportDirectory()).path}$sep${AppPaths.folder}'
        : (await getApplicationSupportDirectory()).path;
    final dir = Directory('$base${sep}Text files')..createSync(recursive: true);
    return dir.path;
  }

  @override
  void mediaAlert(String file, String caption, int seconds, int screen, {LiveEvent? event}) {
    if (overlay.viewers == 0) engine.popUp('🎬 ${caption.isEmpty ? file : caption}');
    overlay.broadcast({
      'type': 'media',
      'screen': screen.clamp(1, 8),
      'url': '/media/${Uri.encodeComponent(file)}',
      'kind': MediaLibrary.isVideo(file) ? 'video' : 'image',
      'text': caption,
      'seconds': seconds,
      if (event?.user != null) 'name': event!.user!.displayName,
    });
  }

  @override
  Future<String?> obsScene(String scene) async {
    try {
      await obs.setScene(scene);
      return null;
    } catch (e) {
      return 'OBS: ${_clean(e)}';
    }
  }

  @override
  Future<String?> obsSource(String source, String scene, int mode) async {
    try {
      await obs.setSource(source, scene, mode);
      return null;
    } catch (e) {
      return 'OBS: ${_clean(e)}';
    }
  }

  @override
  Future<String?> sendChatTo(String platform, String text, {LiveEvent? event}) async {
    final targets = <PlatformId>[
      if (platform.trim().isEmpty || platform == 'same')
        if (event != null) event.platform,
      if (platform == 'all') ...[for (final p in connectedPlatforms) if (_connectors[p]?.canSendChat ?? false) p],
      if (PlatformId.values.asNameMap()[platform] != null) PlatformId.values.asNameMap()[platform]!,
    ];
    if (targets.isEmpty) return 'No platform to send to (sign in to a platform that allows sending)';
    final problems = <String>[];
    for (final p in targets.toSet()) {
      try {
        await sendChat(p, text);
      } catch (e) {
        problems.add('${p.label}: ${_clean(e)}');
      }
    }
    return problems.isEmpty ? null : problems.join(' · ');
  }

  /// Every wheel spin, so Leafious can show the wheel spinning too.
  final _wheelSpins = StreamController<WheelSpin>.broadcast();
  Stream<WheelSpin> get wheelSpins => _wheelSpins.stream;

  Wheel? wheelFor(String idOrName) {
    if (wheels.isEmpty) return null;
    final k = idOrName.trim().toLowerCase();
    for (final w in wheels) {
      if (w.id == idOrName || w.name.toLowerCase() == k) return w;
    }
    return wheels.first;
  }

  @override
  void spinWheel(String wheelId, {LiveEvent? event}) {
    final w = wheelFor(wheelId);
    if (w == null || w.segments.isEmpty) return;
    final i = w.pick();
    const spinMs = 6000;
    overlay.broadcast({
      'type': 'wheel',
      'name': w.name,
      'segments': [for (final s in w.segments) {'label': s.label, 'color': s.color}],
      'result': i,
      'spinMs': spinMs,
      if (event?.user != null) 'by': event!.user!.displayName,
    });
    if (!_wheelSpins.isClosed) {
      _wheelSpins.add(WheelSpin(
        name: w.name,
        labels: [for (final s in w.segments) s.label],
        colors: [for (var k = 0; k < w.segments.length; k++) wheelColor(w.segments[k].color, k)],
        result: i,
        spinMs: spinMs,
        by: event?.user?.displayName,
      ));
    }
    final seg = w.segments[i];
    Future<void>.delayed(const Duration(milliseconds: spinMs + 400), () {
      final rule = seg.action.isEmpty ? null : engine.findRule(seg.action);
      if (rule != null) engine.run(rule, event: event, extra: {'segment': seg.label});
      overlayAlert('🎡 ${seg.label}', event: event);
    });
  }

  @override
  void goalAdd(String goalId, int amount) {
    final g = goals.where((x) => x.id == goalId || x.title.toLowerCase() == goalId.toLowerCase()).firstOrNull ??
        (goals.isEmpty ? null : goals.first);
    if (g == null) return;
    goalBonus[g.id] = (goalBonus[g.id] ?? 0) + amount;
    _scheduleOverlayRefresh();
    notifyListeners();
  }

  @override
  void subathonAdd(int seconds) {
    _subathonAdd(seconds);
    notifyListeners();
  }

  @override
  Future<String?> vtubeHotkey(String hotkey) async {
    try {
      await vtube.trigger(hotkey);
      return null;
    } catch (e) {
      return 'VTube Studio: ${_clean(e)}';
    }
  }

  // ------------------------------------------------------------- quotes
  List<String> get quotes {
    final q = store.readJson('studio.quotes');
    return q is List ? [for (final x in q) '$x'] : <String>[];
  }

  bool get quotesEnabled => store.readJson('studio.quotesOn') != false;
  set quotesEnabled(bool v) {
    store.writeJson('studio.quotesOn', v);
    notifyListeners();
  }

  void addQuote(String text, {String by = ''}) {
    store.writeJson('studio.quotes', [...quotes, by.isEmpty || by == 'me' ? text : '$text (added by $by)']);
    notifyListeners();
  }

  void removeQuote(int i) {
    final q = quotes;
    if (i < 0 || i >= q.length) return;
    q.removeAt(i);
    store.writeJson('studio.quotes', q);
    notifyListeners();
  }

  void _quoteCommand(ChatEvent c) {
    final msg = c.message.trim();
    final rest = msg.length > 6 ? msg.substring(6).trim() : '';
    final q = quotes;
    String? reply;
    if (rest.toLowerCase().startsWith('add ')) {
      if (!(c.sender.isModerator || c.sender.isOwner)) return;
      addQuote(rest.substring(4).trim(), by: c.sender.displayName);
      reply = 'Quote #${q.length + 1} saved!';
    } else if (q.isNotEmpty) {
      final n = int.tryParse(rest);
      final i = (n != null && n >= 1 && n <= q.length) ? n - 1 : DateTime.now().microsecond % q.length;
      reply = 'Quote #${i + 1}: "${q[i]}"';
      overlayAlert('💬 $reply', event: c);
    }
    if (reply != null) unawaited(sendChatTo('', reply, event: c));
  }

  // ------------------------------------------------------------ credits
  void rollCredits() {
    final s = stats;
    List<String> top(Iterable<String> names, [int n = 60]) => names.toSet().take(n).toList();
    final gifters = [for (final g in s.leaderboard) '${g.name} · 🪙 ${g.coins}'];
    final subs = [for (final e in s.support) if (e is SubscribeEvent) e.sender.displayName];
    final raids = [for (final e in s.support) if (e is RaidEvent) '${e.sender.displayName} (${e.viewers})'];
    final chatters = (s.chatters.values.toList()..sort((a, b) => b.count.compareTo(a.count))).map((c) => c.name);
    overlay.broadcast({
      'type': 'credits',
      'sections': [
        if (gifters.isNotEmpty) {'title': '🎁 Top supporters', 'names': gifters},
        if (subs.isNotEmpty) {'title': '⭐ Subscribers', 'names': top(subs)},
        if (raids.isNotEmpty) {'title': '🚀 Raids', 'names': raids},
        if (s.followerNames.isNotEmpty) {'title': '➕ New followers', 'names': top(s.followerNames, 200)},
        if (s.chatters.isNotEmpty) {'title': '💬 Chat', 'names': top(chatters, 200)},
      ],
    });
  }

  @override
  Future<String?> startPoll(String spec, int seconds) async {
    final parts = spec.split('|').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
    if (parts.length < 3) return 'Write the poll as: Question | answer 1 | answer 2';
    final me = PlatformAuth.token(PlatformId.twitch);
    if (me == null) return 'Sign in to Twitch in Settings to run polls';
    try {
      await PlatformAuth.call(PlatformId.twitch, 'POST', 'https://api.twitch.tv/helix/polls', body: {
        'broadcaster_id': me.userId,
        'title': parts.first.length > 60 ? parts.first.substring(0, 60) : parts.first,
        'choices': [for (final c in parts.skip(1).take(5)) {'title': c.length > 25 ? c.substring(0, 25) : c}],
        'duration': seconds.clamp(15, 1800),
      });
      return null;
    } catch (e) {
      return _clean(e);
    }
  }

  @override
  Future<String?> setStreamTitle(String platform, String title) async {
    if (title.trim().isEmpty) return 'Type a title';
    final targets = platform.isEmpty || platform == 'all'
        ? [PlatformId.twitch, PlatformId.kick].where((p) => PlatformAuth.token(p) != null).toList()
        : [if (PlatformId.values.asNameMap()[platform] != null) PlatformId.values.asNameMap()[platform]!];
    if (targets.isEmpty) return 'Sign in to Twitch or Kick in Settings to change the title';
    final problems = <String>[];
    for (final p in targets) {
      try {
        if (p == PlatformId.twitch) {
          final me = PlatformAuth.token(p)!;
          await PlatformAuth.call(p, 'PATCH', 'https://api.twitch.tv/helix/channels?broadcaster_id=${me.userId}', body: {'title': title});
        } else if (p == PlatformId.kick) {
          await PlatformAuth.call(p, 'PATCH', 'https://api.kick.com/public/v1/channels', body: {'stream_title': title});
        } else {
          problems.add('${p.label}: not supported');
        }
      } catch (e) {
        problems.add(_clean(e));
      }
    }
    return problems.isEmpty ? null : problems.join(' · ');
  }

  // -------------------------------------------------------------- games
  void startCoinMatch(int seconds) =>
      overlay.broadcast({'type': 'game', 'game': 'coinmatch', 'action': 'start', 'seconds': seconds});
  void stopCoinMatch() => overlay.broadcast({'type': 'game', 'game': 'coinmatch', 'action': 'stop'});
  void resetPenalty() => overlay.broadcast({'type': 'game', 'game': 'penalty', 'action': 'reset'});

  // ----------------------------------------------------- on stream (ChatLeaf)
  ChatEvent? onStream;

  /// Puts a chat message on stream as a pinned note (Spotlight overlay).
  void showOnStream(ChatEvent c, {int seconds = 12}) {
    onStream = c;
    overlay.broadcast({
      'type': 'spotlight',
      'name': c.sender.displayName,
      'text': c.message,
      'avatar': c.sender.avatarUrl,
      'platform': c.platform.name,
      'seconds': seconds,
    });
    AppLog.i('spotlight: ${c.platform.name} ${c.sender.displayName}');
    notifyListeners();
  }

  void clearOnStream() {
    onStream = null;
    overlay.broadcast({'type': 'spotlight-clear'});
    notifyListeners();
  }

  // --------------------------------------------------------------- recap
  /// End-of-stream summary, ready to paste into Discord (from ChatLeaf).
  String buildRecap({bool discord = true}) {
    String b(String s) => discord ? '**$s**' : s;
    final s = stats;
    final mins = DateTime.now().difference(s.started).inMinutes;
    final dur = mins >= 60 ? '${mins ~/ 60}h ${mins % 60}m' : '${mins}m';
    final out = <String>['🍀 ${b('Stream recap')} - $dur', ''];
    final peaks = s.peakBy.entries.map((e) => '${e.key.label} ${e.value}').join(' · ');
    out.add('${b('Peak audience:')} ${s.peakViewers}${peaks.isEmpty ? '' : ' ($peaks)'}');
    final perPf = s.chatsBy.entries.map((e) => '${e.key.label} ${e.value}').join(' · ');
    out.add('${b('Chat:')} ${s.chats} messages from ${s.chatters.length} people${perPf.isEmpty ? '' : ' ($perPf)'}');
    out.add('${b('Likes:')} ${s.totalLikes} · ${b('New follows:')} ${s.follows} · ${b('Shares:')} ${s.shares}');
    out.add('');
    if (s.support.isNotEmpty) {
      out.add(b('Thank you for the support 💚'));
      for (final e in s.support.take(30)) {
        out.add('  ${e.summary} (${e.platform.label})');
      }
      if (s.support.length > 30) out.add('  + ${s.support.length - 30} more');
      out.add('');
    }
    final loud = s.chatters.values.toList()..sort((a, c) => c.count.compareTo(a.count));
    if (loud.isNotEmpty) {
      out.add(b('Loudest in chat'));
      const medals = ['🥇', '🥈', '🥉', '4.', '5.'];
      for (var i = 0; i < loud.length && i < 5; i++) {
        out.add('  ${medals[i]} ${loud[i].name} (${loud[i].platform.label}, ${loud[i].count})');
      }
      out.add('');
    }
    if (s.firstTimers.isNotEmpty) {
      final names = s.firstTimers.map((k) => s.chatters[k]?.name).whereType<String>().take(30).join(', ');
      if (names.isNotEmpty) out.add('${b('Said hi for the first time:')} $names');
    }
    return out.join('\n').trim();
  }

  void newSession() {
    stats = SessionStats()..liveSince = DateTime.now();
    engine.resetSession();
    feed.clear();
    notifyListeners();
  }

  // ------------------------------------------------------------ overlay
  int goalCurrent(Goal g) =>
      (goalBonus[g.id] ?? 0) +
      switch (g.metric) {
        GoalMetric.likes => stats.totalLikes,
        GoalMetric.follows => stats.follows,
        GoalMetric.coins => stats.coins,
        GoalMetric.shares => stats.shares,
        GoalMetric.gifts => stats.gifts,
        GoalMetric.joins => stats.joins,
        GoalMetric.viewers => stats.viewers,
        GoalMetric.subs => stats.subs,
        GoalMetric.superfans => stats.superfans,
        GoalMetric.custom => 0,
      };

  List<Map<String, dynamic>> _overlaySnapshot() => [
        {
          'type': 'goals',
          'goals': [
            for (final g in goals)
              {'id': g.id, 'title': g.title, 'emoji': g.metric.emoji, 'current': goalCurrent(g), 'target': g.target},
          ],
        },
        {
          'type': 'top',
          'list': [
            for (final r in stats.leaderboard) {'name': r.name, 'avatar': r.avatar, 'coins': r.coins},
          ],
        },
        _statsMessage(),
        subathon.overlay(),
      ];

  Map<String, dynamic> _statsMessage() {
    final s = stats;
    return {
      'type': 'stats',
      'gifts': s.gifts,
      'coins': s.coins,
      if (s.topGift != null)
        'topGift': {'name': s.topGift!.name, 'avatar': s.topGift!.avatar, 'gift': s.topGift!.gift, 'coins': s.topGift!.coins},
      if (s.topStreak != null)
        'topStreak': {
          'name': s.topStreak!.name,
          'avatar': s.topStreak!.avatar,
          'gift': s.topStreak!.gift,
          'count': s.topStreak!.count,
        },
      'last': {
        for (final e in s.last.entries) e.key: {'name': e.value.name, 'avatar': e.value.avatar, 'detail': e.value.detail},
      },
    };
  }

  void _scheduleOverlayRefresh() {
    if (_overlayDebounce?.isActive ?? false) return;
    _overlayDebounce = Timer(const Duration(milliseconds: 800), () {
      for (final m in _overlaySnapshot()) {
        overlay.broadcast(m);
      }
    });
  }

  Future<void> setOverlaysEnabled(bool v) async {
    store.overlaysEnabled = v;
    if (v) {
      await overlay.start();
    } else {
      await overlay.stop();
    }
    notifyListeners();
  }

  void testOverlayAlert() {
    overlay.broadcast({'type': 'alert', 'text': 'Leafious test alert 🍀', 'sound': 'chime'});
  }

  // -------------------------------------------------------------- goals
  void saveGoals() {
    store.goals = goals;
    _scheduleOverlayRefresh();
    notifyListeners();
  }

  // ----------------------------------------------------------- giveaway
  void giveawayOpen(bool open) {
    giveaway.open = open;
    if (open) {
      giveaway.reset();
      overlayAlert('🎁 Giveaway open! Type ${giveaway.keyword} to enter');
      tts.say('Giveaway is open! Type ${giveaway.keyword} in chat to enter.');
    }
    notifyListeners();
  }

  LiveUser? giveawayDraw() {
    final w = giveaway.draw();
    giveaway.open = false;
    if (w != null) {
      unawaited(sound.play('fanfare'));
      overlayAlert('🏆 ${w.displayName} won the giveaway!', event: JoinEvent(platform: PlatformId.tiktok, sender: w));
      tts.say('Congratulations ${w.displayName}, you won the giveaway!');
    }
    notifyListeners();
    return w;
  }

  // ------------------------------------------------------------- feed
  void clearFeed() {
    feed.clear();
    notifyListeners();
  }

  void simulate(LiveEvent e) => _onEvent(e);

  // ----------------------------------------------------------- settings
  Map<String, String> get secrets => store.secrets;
  void setSecret(String key, String value) {
    store.secrets = {...store.secrets, key: value.trim()};
    notifyListeners();
  }

  String get transport => store.transport;
  set transport(String v) {
    store.transport = v;
    notifyListeners();
  }

  void saveTts() {
    store.tts = tts.settings;
    notifyListeners();
  }

  void saveSound({double? volume, bool? enabled}) {
    if (volume != null) sound.volume = store.soundVolume = volume;
    if (enabled != null) sound.enabled = store.soundEnabled = enabled;
    notifyListeners();
  }

  void savePoints() {
    store.points = viewers.settings;
    notifyListeners();
  }

  List<String> get blockedTerms => filter.terms;
  void setBlockedTerms(List<String> terms) {
    filter.terms = terms;
    store.blockedTerms = filter.terms;
    notifyListeners();
  }

  bool get showJoins => store.showJoins;
  set showJoins(bool v) {
    store.showJoins = v;
    notifyListeners();
  }

  bool get showLikes => store.showLikes;
  set showLikes(bool v) {
    store.showLikes = v;
    notifyListeners();
  }

  // -------------------------------------------------------------- rules
  List<Rule> get rules => engine.rules;
  void saveRule(Rule rule) {
    final i = engine.rules.indexWhere((r) => r.id == rule.id);
    if (i >= 0) {
      engine.rules[i] = rule;
    } else {
      engine.rules.add(rule);
    }
    _persistRules();
  }

  void deleteRule(Rule rule) {
    engine.rules.removeWhere((r) => r.id == rule.id);
    _persistRules();
  }

  void toggleRule(Rule rule, bool enabled) {
    rule.enabled = enabled;
    _persistRules();
  }

  /// ▶ Test: fakes the action's own trigger (a "!lionking" chat for a chat
  /// command, a matching gift for a gift trigger…) using the same fake events
  /// as the 🧪 Simulate menu, then runs the steps. Ignores cooldowns.
  void testRule(Rule rule, {int triggerIndex = 0, Audience role = Audience.everyone}) {
    final t = rule.triggers.isEmpty ? const Trigger(type: TriggerType.streamDeck) : rule.triggers[triggerIndex.clamp(0, rule.triggers.length - 1)];
    final e = TestEvents.forTrigger(t, likesSoFar: stats.totalLikes, role: role);
    final match = engine.matchFor(t, e) ?? const <String, String>{};
    engine.run(rule, event: e, extra: {
      'milestone': '${t.number}',
      if (t.type == TriggerType.hotkey || t.type == TriggerType.streamDeck || t.type == TriggerType.midi) 'args': 'test',
      ...match,
    });
  }

  void _persistRules() {
    store.rules = engine.rules;
    refreshHotkeys();
    notifyListeners();
  }

  /// Every action, as JSON (for backups and sharing).
  List<Map<String, dynamic>> exportRules() => [for (final r in engine.rules) r.toJson()];

  /// Adds actions from a backup / shared file. Returns how many were added.
  int importRules(List<dynamic> list, {bool replace = false}) {
    final incoming = <Rule?>[
      for (final j in list)
        if (j is Map)
          (() {
            try {
              return Rule.fromJson(j.cast<String, dynamic>()).copy();
            } catch (_) {
              return null;
            }
          })(),
    ].whereType<Rule>().toList();
    if (replace) engine.rules = incoming;
    if (!replace) engine.rules.addAll(incoming);
    _persistRules();
    return incoming.length;
  }

  @override
  void dispose() {
    mobile?.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    _activitySub?.cancel();
    _ticker?.cancel();
    _overlayDebounce?.cancel();
    for (final c in _connectors.values) {
      c.dispose();
    }
    store.viewers = viewers.toJson();
    store.writeJson('studio.subathon', subathon.toJson());
    obs.close();
    vtube.close();
    hotkeys.dispose();
    midi.dispose();
    tips.stop();
    overlay.stop();
    tts.stop();
    engine.dispose();
    super.dispose();
  }
}
