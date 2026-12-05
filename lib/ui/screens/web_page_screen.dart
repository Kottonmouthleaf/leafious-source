import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../platforms/tiktok/web/web_env.dart';
import '../theme.dart';

/// Simple in-app browser (used for the optional backup-connection signup).
class WebPageScreen extends StatelessWidget {
  const WebPageScreen({super.key, required this.title, required this.url, this.footer});
  final String title;
  final String url;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: LD.bg2, title: Text(title)),
      body: Column(children: [
        Expanded(
          child: FutureBuilder<void>(
            future: WebEnv.ensure(),
            builder: (context, snap) => snap.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator())
                : WebEnv.available
                    ? InAppWebView(
                        webViewEnvironment: WebEnv.env,
                        initialUrlRequest: URLRequest(url: WebUri(url)),
                        initialSettings: WebEnv.settings(),
                      )
                    : Center(child: Text(WebEnv.problem ?? 'Browser unavailable')),
          ),
        ),
        ?footer,
      ]),
    );
  }
}
