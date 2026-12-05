import 'package:flutter/material.dart';

import '../core/app_log.dart';
import '../ui/screens/actions_screen.dart';
import '../ui/screens/settings_screen.dart';
import '../ui/theme.dart';
import 'after_stream_screen.dart';
import 'mobile_live_screen.dart';

/// Mobile mode: four simple tabs. Overlays, docks, ChatLeaf, OBS and the
/// other PC-only parts of Leafious are not shown on phones.
class MobileShell extends StatefulWidget {
  const MobileShell({super.key});
  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  int _index = 0;
  final Set<int> _opened = {0};

  static const _tabs = <(IconData, String, Widget)>[
    (Icons.sensors_rounded, 'Live', MobileLiveScreen()),
    (Icons.bolt_rounded, 'Actions', ActionsScreen()),
    (Icons.insights_rounded, 'After stream', AfterStreamScreen()),
    (Icons.settings_rounded, 'Settings', SettingsScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: [
        for (var i = 0; i < _tabs.length; i++) _opened.contains(i) ? _tabs[i].$3 : const SizedBox(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        height: 68,
        onDestinationSelected: (i) {
          AppLog.i('nav: ${_tabs[i].$2}');
          setState(() {
            _index = i;
            _opened.add(i);
          });
        },
        destinations: [
          for (final t in _tabs) NavigationDestination(icon: Icon(t.$1), selectedIcon: Icon(t.$1, color: LD.neon), label: t.$2),
        ],
      ),
    );
  }
}
