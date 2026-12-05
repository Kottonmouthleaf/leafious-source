import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/app_log.dart';
import '../tiktok/web/web_env.dart';

/// Loads a JSON URL in a hidden real browser and returns the page text.
///
/// Some sites (Kick) sit behind bot protection that refuses plain app
/// requests (HTTP 403) but lets a real browser through. This is the fallback.
class WebFetch {
  static Future<String?> text(String url, {Duration timeout = const Duration(seconds: 30)}) async {
    await WebEnv.ensure();
    if (!WebEnv.available) return null;
    final done = Completer<String?>();
    HeadlessInAppWebView? view;
    Timer? poll;

    Future<void> check(InAppWebViewController c) async {
      try {
        final t = await c.evaluateJavascript(source: 'document.body ? document.body.innerText : ""');
        final s = '${t ?? ''}'.trim();
        // Bot checks show a "Just a moment..." page first; wait for the JSON.
        if ((s.startsWith('{') || s.startsWith('[')) && !done.isCompleted) done.complete(s);
      } catch (_) {}
    }

    view = HeadlessInAppWebView(
      webViewEnvironment: WebEnv.env,
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialSettings: WebEnv.settings(),
      onLoadStop: (c, _) {
        check(c);
        poll ??= Timer.periodic(const Duration(seconds: 2), (_) => check(c));
      },
    );
    try {
      await view.run();
      return await done.future.timeout(timeout, onTimeout: () => null);
    } catch (e) {
      AppLog.i('web fetch failed for $url ($e)');
      return null;
    } finally {
      poll?.cancel();
      try {
        await view.dispose();
      } catch (_) {}
    }
  }
}
