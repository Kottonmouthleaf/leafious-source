import 'dart:async';
import 'dart:io';
import '../../../core/app_paths.dart';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../core/app_log.dart';

/// Shared setup for the built-in TikTok web engine (sign-in + connection).
///
/// The engine is started ONLY when something needs it (sign-in, connecting,
/// the backup-key page) - never at app launch. Windows uses Microsoft Edge
/// WebView2, Android the system WebView, iOS WKWebView. Sign-in cookies are
/// shared between the sign-in screen and the hidden live connection.
class WebEnv {
  static WebViewEnvironment? env;
  static bool available = true;
  static String? problem;
  static Future<void>? _starting;

  /// Kept for startup compatibility: does nothing heavy any more.
  static Future<void> init() async {}

  /// Starts the web engine on first use. Safe to call many times.
  static Future<void> ensure() {
    if (!Platform.isWindows || env != null) return Future.value();
    return _starting ??= _start();
  }

  static Future<void> _start() async {
    try {
      final version = await WebViewEnvironment.getAvailableVersion();
      if (version == null) {
        available = false;
        problem = 'Microsoft Edge WebView2 is missing. Install it from '
            'go.microsoft.com/fwlink/p/?LinkId=2124703 and restart Leafious.';
        AppLog.i('web engine: WebView2 missing');
        return;
      }
      final base = Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
      env = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(userDataFolder: '$base\\${AppPaths.folder}\\WebView2'),
      );
      AppLog.i('web engine: started (WebView2 $version)');
    } catch (e) {
      available = false;
      problem = 'Could not start the built-in browser: $e';
      AppLog.e('web engine: $e');
    }
  }

  /// TikTok only serves the LIVE web page (with chat) to desktop browsers.
  static const desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36';

  static InAppWebViewSettings settings() => InAppWebViewSettings(
        userAgent: desktopUserAgent,
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: true,
        allowsInlineMediaPlayback: true,
        thirdPartyCookiesEnabled: true,
        supportZoom: true,
      );

  /// JavaScript handler arguments, compatible with both the 6.1 (List) and
  /// 6.2 (JavaScriptHandlerFunctionData) callback styles.
  static List<dynamic> args(dynamic data) {
    if (data is List) return data;
    try {
      return List<dynamic>.from((data as dynamic).args as List);
    } catch (_) {
      return const [];
    }
  }

  static Future<CookieManager> cookies() async {
    await ensure();
    return CookieManager.instance(webViewEnvironment: env);
  }
}
