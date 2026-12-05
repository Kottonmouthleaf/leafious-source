import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../platforms/tiktok/web/web_env.dart';
import '../../platforms/velora/velora_auth.dart';
import '../theme.dart';

/// Velora's own sign-in page inside Leafious. The password goes only to
/// Velora; Leafious gets a token that can be revoked any time on Velora.
/// Pops with the signed-in [VeloraAccount], or null.
class VeloraLoginScreen extends StatefulWidget {
  const VeloraLoginScreen({super.key});
  @override
  State<VeloraLoginScreen> createState() => _VeloraLoginScreenState();
}

class _VeloraLoginScreenState extends State<VeloraLoginScreen> {
  final Future<void> _ready = WebEnv.ensure();
  late final ({Uri url, String verifier, String state}) _flow;
  double _progress = 0;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _flow = VeloraAuth.begin();
    // The local server also catches the redirect, in case the page gets there.
    VeloraAuth.pending!.future.then(_finish);
  }

  Future<void> _finish(Uri redirect) async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      final account = await VeloraAuth.finish(redirect, _flow.verifier, _flow.state);
      if (mounted) Navigator.of(context).pop(account);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e'.replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  bool _isRedirect(WebUri? u) => u != null && u.toString().startsWith(VeloraAuth.redirectUri);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: LD.bg2,
        title: const Row(children: [
          Text('✨', style: TextStyle(fontSize: 22)),
          SizedBox(width: 10),
          Text('Sign in with Velora', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _progress < 1 || _busy ? LinearProgressIndicator(value: _busy ? null : _progress, minHeight: 3) : const SizedBox(height: 3),
        ),
      ),
      body: Column(children: [
        if (_error != null)
          Container(
            width: double.infinity,
            color: LD.red.withValues(alpha: .2),
            padding: const EdgeInsets.all(12),
            child: Text(_error!, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        Expanded(
          child: FutureBuilder<void>(
            future: _ready,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (!WebEnv.available) {
                return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(WebEnv.problem ?? 'The built-in browser is not available.')));
              }
              return InAppWebView(
                webViewEnvironment: WebEnv.env,
                initialUrlRequest: URLRequest(url: WebUri.uri(_flow.url)),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  useShouldOverrideUrlLoading: true,
                  thirdPartyCookiesEnabled: true,
                ),
                shouldOverrideUrlLoading: (c, action) async {
                  final u = action.request.url;
                  if (_isRedirect(u)) {
                    unawaited(_finish(u!.uriValue));
                    return NavigationActionPolicy.CANCEL;
                  }
                  return NavigationActionPolicy.ALLOW;
                },
                onLoadStart: (c, u) {
                  if (_isRedirect(u)) unawaited(_finish(u!.uriValue));
                },
                onProgressChanged: (c, p) => setState(() => _progress = p / 100),
              );
            },
          ),
        ),
      ]),
    );
  }
}
