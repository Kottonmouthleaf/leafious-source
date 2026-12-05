import 'package:flutter/material.dart';

import '../../automation/test_events.dart';
import '../app_scope.dart';

/// Test Lab: sends fake events through the real pipeline so actions can be
/// tested without being live. Uses the same fake events as the ▶ Test button.
class SimulateMenu extends StatelessWidget {
  const SimulateMenu({super.key});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Send a test event',
      icon: const Text('🧪', style: TextStyle(fontSize: 22)),
      onSelected: (v) {
        final state = AppScope.read(context);
        state.simulate(TestEvents.byKey(v, likesSoFar: state.stats.totalLikes));
      },
      itemBuilder: (_) => [
        for (final (key, label) in TestEvents.menu) PopupMenuItem(value: key, child: Text(label)),
      ],
    );
  }
}
