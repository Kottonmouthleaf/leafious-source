import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import '../../platforms/common/platform_auth.dart';
import '../../platforms/velora/velora_auth.dart';
import '../chatleaf/chatleaf_bridge.dart';
import '../studio/media_library.dart';
import 'overlay_pages.dart';

/// Tiny local web server for stream overlays (like Tikfinity's widgets).
///
/// Runs on this device. OBS / TikTok LIVE Studio on the same PC use
/// http://localhost:PORT/..., another device on the same Wi-Fi uses the LAN
/// address. Pages get live updates over a WebSocket at /ws.
class OverlayServer {
  OverlayServer({this.preferredPort = 21213});

  final int preferredPort;
  HttpServer? _server;
  final Set<WebSocket> _clients = {};
  String? lanAddress;
  String? error;

  /// Messages sent to a page when it first connects (current goals etc.).
  List<Map<String, dynamic>> Function()? snapshot;

  /// The ChatLeaf panel / OBS dock (served at /chatleaf/).
  ChatLeafBridge? chatleaf;

  bool get running => _server != null;
  int get port => _server?.port ?? preferredPort;
  int get viewers => _clients.length;

  String url(String overlay, {bool lan = false}) =>
      'http://${lan && lanAddress != null ? lanAddress : 'localhost'}:$port/$overlay';

  Future<void> start() async {
    if (running) return;
    error = null;
    for (var p = preferredPort; p < preferredPort + 10; p++) {
      try {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, p);
        break;
      } catch (_) {/* port busy - try next */}
    }
    if (_server == null) {
      error = 'Could not open an overlay port.';
      return;
    }
    _server!.listen(_handle, onError: (_) {});
    lanAddress = await _findLanAddress();
  }

  Future<void> stop() async {
    for (final c in _clients.toList()) {
      await c.close();
    }
    _clients.clear();
    await chatleaf?.close();
    await _server?.close(force: true);
    _server = null;
  }

  void broadcast(Map<String, dynamic> message) {
    if (_clients.isEmpty) return;
    final text = jsonEncode(message);
    for (final c in _clients.toList()) {
      try {
        c.add(text);
      } catch (_) {
        _clients.remove(c);
      }
    }
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final path = req.uri.path;
      if (path == '/auth/twitch' || path == '/auth/kick' || path == '/auth/youtube') {
        final ok = PlatformAuth.redirected(path.substring(6), req.uri);
        res.headers.contentType = ContentType.html;
        res.write('<!doctype html><meta charset="utf-8"><body style="font:18px system-ui;background:#07130c;color:#e8ffe9;'
            'display:grid;place-items:center;height:90vh"><div>🍀 ${ok ? 'Signed in! You can close this tab and go back to Leafious.' : 'This sign-in link expired - press Sign in again in Leafious.'}</div>');
        await res.close();
        return;
      }
      if (path == '/auth/velora') {
        VeloraAuth.redirected(req.uri);
        res.headers.contentType = ContentType.html;
        res.write('<!doctype html><meta charset="utf-8"><body style="font:18px system-ui;background:#07130c;color:#e8ffe9;'
            'display:grid;place-items:center;height:90vh"><div>🍀 Velora sign-in received. You can close this and go back to Leafious.</div>');
        await res.close();
        return;
      }
      if (chatleaf != null && await chatleaf!.handle(req)) return;
      if (path == '/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
        final ws = await WebSocketTransformer.upgrade(req);
        _clients.add(ws);
        for (final m in snapshot?.call() ?? const <Map<String, dynamic>>[]) {
          ws.add(jsonEncode(m));
        }
        ws.listen((_) {}, onDone: () => _clients.remove(ws), onError: (_) => _clients.remove(ws));
        return;
      }
      if (path.startsWith('/sounds/')) {
        final name = path.substring('/sounds/'.length).replaceAll(RegExp(r'[^a-z0-9_.]'), '');
        return await _asset(res, 'assets/sounds/$name', 'audio/wav');
      }
      if (path.startsWith('/media/')) {
        return await MediaLibrary.serve(req, Uri.decodeComponent(path.substring('/media/'.length)));
      }
      if (path == '/logo.png') return await _asset(res, 'assets/images/fourleaf_icon.png', 'image/png');

      final html = OverlayPages.page(path);
      if (html == null) {
        res.statusCode = HttpStatus.notFound;
        res.write('Not found');
      } else {
        res.headers.contentType = ContentType.html;
        res.headers.set('cache-control', 'no-store');
        res.write(html);
      }
    } catch (_) {
      res.statusCode = HttpStatus.internalServerError;
    }
    await res.close();
  }

  Future<void> _asset(HttpResponse res, String key, String type) async {
    try {
      final data = await rootBundle.load(key);
      res.headers.set('content-type', type);
      res.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (_) {
      res.statusCode = HttpStatus.notFound;
    }
    await res.close();
  }

  static Future<String?> _findLanAddress() async {
    try {
      final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final i in ifaces) {
        for (final a in i.addresses) {
          final ip = a.address;
          if (ip.startsWith('192.168.') || ip.startsWith('10.') || RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip)) {
            return ip;
          }
        }
      }
    } catch (_) {}
    return null;
  }
}
