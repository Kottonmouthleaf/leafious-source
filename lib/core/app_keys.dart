import 'dart:convert';
import 'dart:io';

import 'app_paths.dart';

/// App keys for "Sign in with …" buttons (registered once by 4Leaf on
/// each platform's developer site). Built-in values ship with Leafious; a
/// keys.json next to Leafious.exe or in %LOCALAPPDATA%\Leafious overrides them:
///
///   { "veloraClientId": "…", "veloraClientSecret": "…" }
class AppKeys {
  // Fill these in once the Leafious app is registered on developer.velora.tv.
  static const _veloraClientId = '';
  static const _veloraClientSecret = '';

  static String veloraClientId = _veloraClientId;
  static String veloraClientSecret = _veloraClientSecret;

  // Twitch (dev.twitch.tv, public client), Kick (kick.com → Developer) and
  // Google (YouTube Data API v3, Desktop app). Fill in once registered.
  static String twitchClientId = '';
  static String kickClientId = '';
  static String kickClientSecret = '';
  static String googleClientId = '';
  static String googleClientSecret = '';

  static Future<void> load() async {
    final places = <String>[
      if (Platform.isWindows) '${File(Platform.resolvedExecutable).parent.path}\\keys.json',
      if (Platform.isWindows && Platform.environment['LOCALAPPDATA'] != null)
        '${Platform.environment['LOCALAPPDATA']}\\${AppPaths.folder}\\keys.json',
    ];
    for (final path in places) {
      try {
        final f = File(path);
        if (!await f.exists()) continue;
        final j = jsonDecode(await f.readAsString());
        if (j is! Map) continue;
        String v(String k) => '${j[k] ?? ''}'.trim();
        if (v('veloraClientId').isNotEmpty) veloraClientId = v('veloraClientId');
        if (v('veloraClientSecret').isNotEmpty) veloraClientSecret = v('veloraClientSecret');
        if (v('twitchClientId').isNotEmpty) twitchClientId = v('twitchClientId');
        if (v('kickClientId').isNotEmpty) kickClientId = v('kickClientId');
        if (v('kickClientSecret').isNotEmpty) kickClientSecret = v('kickClientSecret');
        if (v('googleClientId').isNotEmpty) googleClientId = v('googleClientId');
        if (v('googleClientSecret').isNotEmpty) googleClientSecret = v('googleClientSecret');
      } catch (_) {}
    }
  }
}
