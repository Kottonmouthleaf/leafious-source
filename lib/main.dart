import 'dart:async';
import 'dart:io' show Platform, exit;
import 'dart:ui';

import 'package:flutter/material.dart';

import 'core/app_mode.dart';
import 'mobile/mobile_session.dart';
import 'core/app_keys.dart';
import 'core/app_log.dart';
import 'core/app_paths.dart';
import 'core/single_instance.dart';
import 'core/version.dart';
import 'state/app_state.dart';
import 'state/settings_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';


void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    if (AppMode.isMobile) MobileSession.prepare();
    if (await SingleInstance.alreadyRunning()) exit(0);
    AppPaths.migrate();
    AppLog.init(version: appVersion);
    FlutterError.onError = (details) {
      AppLog.e(details.exception, details.stack);
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      AppLog.e(error, stack);
      return true; // handled - keep the app running
    };

    await AppKeys.load();
    final store = await SettingsStore.open();
    final state = AppState(store);
    await state.init();
    runApp(LeafiousApp(state: state));
  }, (error, stack) => AppLog.e(error, stack));
}

class LeafiousApp extends StatefulWidget {
  const LeafiousApp({super.key, required this.state});
  final AppState state;
  @override
  State<LeafiousApp> createState() => _LeafiousAppState();
}

class _LeafiousAppState extends State<LeafiousApp> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onExitRequested: () async {
        AppLog.closedNormally();
        return AppExitResponse.exit;
      },
      onDetach: AppLog.closedNormally,
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: MaterialApp(
        title: 'Leafious',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        darkTheme: buildTheme(),
        themeMode: ThemeMode.dark,
        home: const HomeShell(),
        // Windows: Flutter's accessibility bridge (answering WM_GETOBJECT inside
        // the window procedure) was crashing in flutter_windows.dll when other
        // apps read the window - screen tools, overlays, multi-monitor helpers.
        // Keeping Leafious's semantics tree to a single node avoids it.
        builder: (context, child) =>
            Platform.isWindows ? ExcludeSemantics(child: child ?? const SizedBox()) : child ?? const SizedBox(),
      ),
    );
  }
}
