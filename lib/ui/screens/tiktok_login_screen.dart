import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/app_log.dart';
import '../../platforms/tiktok/web/web_env.dart';
import '../../state/settings_store.dart';
import '../theme.dart';

/// TikTok's own sign-in page inside Leafious. As soon as the user is signed
/// in we read their username/avatar and close. The password goes only to
/// TikTok; Leafious never sees it.
class TikTokLoginScreen extends StatefulWidget {
  const TikTokLoginScreen({super.key});
  @override
  State<TikTokLoginScreen> createState() => _TikTokLoginScreenState();
}

class _TikTokLoginScreenState extends State<TikTokLoginScreen> {
  InAppWebViewController? _web;
  Timer? _poll;
  bool _done = false;
  double _progress = 0;
  final Future<void> _ready = WebEnv.ensure();

  @override
  void initState() {
    super.initState();
    AppLog.i('login: opened TikTok sign-in');
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final web = _web;
    if (web == null || _done) return;
    try {
      final res = await web.callAsyncJavaScript(functionBody: '''
        const r = await fetch('https://www.tiktok.com/passport/web/account/info/?aid=1459&app_language=en&device_platform=web_pc',
                              { credentials: 'include' });
        return await r.text();
      ''');
      final text = res?.value;
      if (text is! String) return;
      final json = jsonDecode(text);
      final data = json is Map ? json['data'] : null;
      if (data is! Map) return;
      final username = '${data['username'] ?? ''}'.trim();
      if (username.isEmpty) return;
      _done = true;
      _poll?.cancel();
      if (!mounted) return;
      Navigator.of(context).pop(TikTokAccount(
        username: username,
        nickname: '${data['screen_name'] ?? data['name'] ?? username}',
        avatarUrl: data['avatar_url'] as String?,
      ));
    } catch (_) {/* not signed in yet */}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: LD.bg2,
        title: const Row(children: [
          LeafLogo(size: 32),
          SizedBox(width: 10),
          Text('Sign in with TikTok', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _progress < 1 ? LinearProgressIndicator(value: _progress, minHeight: 3) : const SizedBox(height: 3),
        ),
      ),
      body: FutureBuilder<void>(
        future: _ready,
        builder: (context, snap) => snap.connectionState != ConnectionState.done
            ? const Center(child: CircularProgressIndicator())
            : !WebEnv.available
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(WebEnv.problem ?? 'Browser unavailable')))
          : Column(children: [
              Container(
                width: double.infinity,
                color: LD.surface,
                padding: const EdgeInsets.all(12),
                child: const Text(
                  '🔒 This is TikTok\'s own sign-in page. Your password goes only to TikTok. '
                  'Leafious closes this window automatically once you\'re in.',
                  style: TextStyle(color: LD.muted),
                ),
              ),
              Expanded(
                child: InAppWebView(
                  webViewEnvironment: WebEnv.env,
                  initialUrlRequest: URLRequest(url: WebUri('https://www.tiktok.com/login')),
                  initialSettings: WebEnv.settings(),
                  onWebViewCreated: (c) => _web = c,
                  onProgressChanged: (c, p) => setState(() => _progress = p / 100),
                  onLoadStop: (c, url) => _check(),
                ),
              ),
            ]),
      ),
    );
  }
}
