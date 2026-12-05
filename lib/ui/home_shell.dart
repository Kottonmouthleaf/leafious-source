import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_mode.dart';
import '../mobile/mobile_shell.dart';
import '../automation/automation_engine.dart';
import '../core/app_log.dart';
import '../core/version.dart';
import '../features/update/update_service.dart';
import 'widgets/update_dialog.dart';
import 'widgets/wheel_spin_dialog.dart';
import 'app_scope.dart';
import 'screens/actions_screen.dart';
import 'screens/giveaway_screen.dart';
import 'screens/goals_screen.dart';
import 'screens/home_screen.dart';
import 'screens/chatleaf_screen.dart';
import 'screens/docks_screen.dart';
import 'screens/studio_screen.dart';
import 'screens/more_screen.dart';
import 'screens/overlays_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sounds_tts_screen.dart';
import 'screens/viewers_screen.dart';
import 'theme.dart';

class _Dest {
  const _Dest(this.icon, this.label, this.screen);
  final IconData icon;
  final String label;
  final Widget screen;
}

/// Phones: 5-tab bottom bar (+ "More"). Windows/tablets: full side menu.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _wideIndex = 0;

  /// Pages are only built once they've been opened (keeps start-up light).
  final Set<String> _opened = {'Home'};
  int _phoneIndex = 0;
  StreamSubscription<AlertMessage>? _alertSub;
  StreamSubscription<WheelSpin>? _wheelSub;
  StreamSubscription<void>? _settingsSub;
  Timer? _updateTimer;
  bool _updateShown = false;

  @override
  void initState() {
    super.initState();
    // First check a few seconds after start, then every hour, so a new
    // release pops up on everyone's screen soon after it's published.
    Future<void>.delayed(const Duration(seconds: 4), _checkForUpdate);
    _updateTimer = Timer.periodic(const Duration(hours: 1), (_) => _checkForUpdate());
    WidgetsBinding.instance.addPostFrameCallback((_) => _announceUpdated());
  }

  /// After an update, say so once (and that nothing was lost).
  void _announceUpdated() {
    if (!mounted) return;
    final store = AppScope.read(context).store;
    final last = store.readJson('update.lastRun');
    store.writeJson('update.lastRun', appVersion);
    if (last is String && last.isNotEmpty && UpdateService.isNewer(appVersion, last)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('Updated to Leafious $appVersion. Your settings and connections were kept.'),
      ));
    }
  }

  Future<void> _checkForUpdate() async {
    if (!mounted || _updateShown) return;
    final store = AppScope.read(context).store;
    if (!store.autoUpdateCheck) return;
    final info = await UpdateService.check(appVersion);
    if (info == null || !mounted || info.version == store.skippedVersion) return;
    _updateShown = true;
    await showUpdateDialog(context, info, appVersion, onSkip: () => store.skippedVersion = info.version);
    _updateShown = false;
  }

  static const _all = [
    _Dest(Icons.home_rounded, 'Home', HomeScreen()),
    _Dest(Icons.forum_rounded, 'ChatLeaf', ChatLeafScreen()),
    _Dest(Icons.dashboard_customize_rounded, 'Docks', DocksScreen()),
    _Dest(Icons.bolt_rounded, 'Actions', ActionsScreen()),
    _Dest(Icons.casino_rounded, 'Studio', StudioScreen()),
    _Dest(Icons.record_voice_over_rounded, 'Sounds & TTS', SoundsTtsScreen()),
    _Dest(Icons.layers_rounded, 'Overlays', OverlaysScreen()),
    _Dest(Icons.flag_rounded, 'Goals', GoalsScreen()),
    _Dest(Icons.emoji_events_rounded, 'Viewers', ViewersScreen()),
    _Dest(Icons.card_giftcard_rounded, 'Giveaway', GiveawayScreen()),
    _Dest(Icons.settings_rounded, 'Settings', SettingsScreen()),
  ];

  static const _phone = [
    _Dest(Icons.home_rounded, 'Home', HomeScreen()),
    _Dest(Icons.forum_rounded, 'ChatLeaf', ChatLeafScreen()),
    _Dest(Icons.bolt_rounded, 'Actions', ActionsScreen()),
    _Dest(Icons.layers_rounded, 'Overlays', OverlaysScreen()),
    _Dest(Icons.grid_view_rounded, 'More', MoreScreen()),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _settingsSub ??= AppScope.read(context).settingsRequests.listen((_) => _openSettings());
    _alertSub ??= AppScope.read(context).engine.alerts.listen((a) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('🔔 ${a.text}')));
    });
    _wheelSub ??= AppScope.read(context).wheelSpins.listen((spin) {
      if (mounted) showWheelSpin(context, spin);
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _alertSub?.cancel();
    _wheelSub?.cancel();
    _settingsSub?.cancel();
    super.dispose();
  }

  /// Settings → Accounts & connections, from Home or the ChatLeaf panel.
  void _openSettings() {
    if (!mounted) return;
    AppLog.i('nav: Settings (connections)');
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      setState(() {
        _wideIndex = _all.indexWhere((d) => d.label == 'Settings');
        _opened.add('Settings');
      });
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AppMode.isMobile) return const MobileShell();
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      return Scaffold(
        body: Row(children: [
          _SideMenu(
            selected: _wideIndex,
            items: _all,
            onSelect: (i) {
              AppLog.i('nav: ${_all[i].label}');
              setState(() {
                _wideIndex = i;
                _opened.add(_all[i].label);
              });
            },
          ),
          Expanded(child: IndexedStack(index: _wideIndex, children: [for (final d in _all) _opened.contains(d.label) ? d.screen : const SizedBox()])),
        ]),
      );
    }
    return Scaffold(
      body: IndexedStack(index: _phoneIndex, children: [for (final d in _phone) _opened.contains(d.label) ? d.screen : const SizedBox()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _phoneIndex,
        height: 68,
        onDestinationSelected: (i) {
          AppLog.i('nav: ${_phone[i].label}');
          setState(() {
            _phoneIndex = i;
            _opened.add(_phone[i].label);
          });
        },
        destinations: [
          for (final d in _phone)
            NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.icon, color: LD.neon), label: d.label),
        ],
      ),
    );
  }
}

class _SideMenu extends StatelessWidget {
  const _SideMenu({required this.selected, required this.items, required this.onSelect});
  final int selected;
  final List<_Dest> items;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final live = state.isLive;
    return Container(
      width: 230,
      decoration: BoxDecoration(
        color: LD.bg2,
        border: Border(right: BorderSide(color: LD.neon.withValues(alpha: 0.15))),
      ),
      child: SafeArea(
        child: Column(children: [
          const SizedBox(height: 18),
          const LeafLogo(size: 84),
          const SizedBox(height: 10),
          const GradientText('Leafious', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          const Text('by 4Leaf', style: TextStyle(color: LD.muted, fontSize: 12)),
          const SizedBox(height: 10),
          Pill(live ? '● LIVE' : '○ OFFLINE', color: live ? LD.neon : LD.muted),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(horizontal: 10), children: [
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onSelect(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: i == selected
                              ? LinearGradient(colors: [LD.neon.withValues(alpha: .25), LD.purple.withValues(alpha: .12)])
                              : null,
                          border: Border.all(color: i == selected ? LD.neon.withValues(alpha: .6) : Colors.transparent),
                        ),
                        child: Row(children: [
                          Icon(items[i].icon, color: i == selected ? LD.neon : LD.muted, size: 22),
                          const SizedBox(width: 12),
                          Text(items[i].label,
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, color: i == selected ? LD.text : LD.muted)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('4Leaf Software & Development', textAlign: TextAlign.center, style: TextStyle(color: LD.muted, fontSize: 10)),
          ),
        ]),
      ),
    );
  }
}
