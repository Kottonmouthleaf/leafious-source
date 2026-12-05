import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import '../../core/live_event.dart';
import '../../core/platform_connector.dart';
import 'dock_pages.dart';

/// Serves the ChatLeaf panel (assets/chatleaf) from Leafious's local server and
/// speaks the same little API the original ChatLeaf engine did:
///
///   GET  /chatleaf/          the panel (also used as an OBS Custom Browser Dock)
///   GET  /chatleaf/overlay.html   ChatLeaf's spotlight / chat / alerts overlays
///   GET  /events             Server-Sent Events: pchat, pevent, pviewers, pstatus, pdelete
///   POST /bus                panel -> overlays relay (show / clear / feed / event)
///   GET  /api/state          every platform's status
///   POST /api/connect        {platform, channel}
///   POST /api/disconnect     {platform}
///
/// Leafious's own connectors do the platform work, so the panel, the dock and
/// the Leafious window always show the same chat.
class ChatLeafBridge {
  ChatLeafBridge({
    required this.states,
    required this.connect,
    required this.disconnect,
    this.onShow,
    this.onClear,
    this.onOpenSettings,
    this.send,
    this.control,
    this.sounds,
    this.runAction,
    this.actionNames,
    this.mod,
  });

  final List<Map<String, dynamic>> Function() states;
  final Future<void> Function(PlatformId id, String channel) connect;
  final Future<void> Function(PlatformId id) disconnect;
  final void Function(Map<String, dynamic> msg, int seconds)? onShow;
  final void Function()? onClear;
  final void Function()? onOpenSettings;
  final Future<void> Function(PlatformId id, String text)? send;

  /// Quick-controls dock: 'test', 'clear', 'sound' (+ sound id).
  final void Function(String action, String? sound)? control;
  final List<Map<String, String>> Function()? sounds;

  /// Stream Deck / Touch Portal / links: run an action by name.
  final bool Function(String name, Map<String, String> args)? runAction;
  final List<String> Function()? actionNames;
  final Future<void> Function(PlatformId id, String action,
      {int duration, String userId, String userName, String messageId})? mod;

  final Set<HttpResponse> _clients = {};
  String? _lastShow;
  Timer? _ping;
  int _seq = 0;

  static const _files = {
    '': ('index.html', 'text/html; charset=utf-8'),
    'index.html': ('index.html', 'text/html; charset=utf-8'),
    'app.js': ('app.js', 'application/javascript; charset=utf-8'),
    'styles.css': ('styles.css', 'text/css; charset=utf-8'),
    'overlay.html': ('overlay.html', 'text/html; charset=utf-8'),
  };

  int get clients => _clients.length;

  /// Returns true when the request was handled (the response is then owned here).
  Future<bool> handle(HttpRequest req) async {
    final path = req.uri.path;
    final res = req.response;
    // Read-only feeds are open to other apps' pages. Anything that acts
    // (send chat, connect, overlay control) only answers this PC, and never a
    // random website open in a browser - otherwise any page could post in
    // your chat.
    if (req.method == 'GET' && (path == '/api/state' || path == '/api/sounds' || path == '/events' || path == '/health')) {
      res.headers.set('access-control-allow-origin', '*');
    }
    if (req.method == 'POST' && (path.startsWith('/api/') || path == '/bus') && !_trusted(req)) {
      return _json(res, {'error': 'Only Leafious, ChatLeaf and tools on this PC can do that'}, status: 403);
    }
    if (path == '/chatleaf' || path == '/dock') {
      res.statusCode = HttpStatus.found;
      res.headers.set('location', '/chatleaf/${req.uri.hasQuery ? '?${req.uri.query}' : ''}');
      await res.close();
      return true;
    }
    final dock = DockPages.page(path);
    if (dock != null) {
      res.headers.set('content-type', 'text/html; charset=utf-8');
      res.headers.set('cache-control', 'no-cache');
      res.write(dock);
      await res.close();
      return true;
    }
    if (path.startsWith('/chatleaf/')) {
      final f = _files[path.substring('/chatleaf/'.length)];
      if (f == null) return false;
      try {
        final text = await rootBundle.loadString('assets/chatleaf/${f.$1}', cache: false);
        res.headers.set('content-type', f.$2);
        res.headers.set('cache-control', 'no-cache');
        res.write(text);
      } catch (_) {
        res.statusCode = HttpStatus.notFound;
      }
      await res.close();
      return true;
    }
    switch (path) {
      case '/events':
        _openStream(res);
        return true;
      case '/bus':
        final body = await _body(req);
        if (body != null) _bus(body);
        res.statusCode = HttpStatus.noContent;
        await res.close();
        return true;
      case '/health':
        return _json(res, {'app': 'leafious', 'overlays': _clients.length});
      case '/api/state':
        return _json(res, states());
      case '/api/run':
        if (!_trusted(req, allowGet: true)) return _json(res, {'error': 'Only apps on this PC can run actions'}, status: 403);
        final name = req.uri.queryParameters['action'] ?? req.uri.queryParameters['name'] ?? '';
        final args = Map<String, String>.from(req.uri.queryParameters)..remove('action')..remove('name');
        if (name.isEmpty || runAction == null) return _json(res, {'error': 'Add ?action=NAME'}, status: 400);
        final ok = runAction!(name, args);
        return _json(res, ok ? {'ok': true, 'action': name} : {'error': 'No enabled action called "$name"'}, status: ok ? 200 : 404);
      case '/api/actions':
        return _json(res, actionNames?.call() ?? const []);
      case '/api/sounds':
        return _json(res, sounds?.call() ?? const []);
      case '/api/control':
        final body = await _body(req);
        final map = body == null ? null : jsonDecode(body);
        if (map is! Map || control == null) return _json(res, {'error': 'Unknown control'}, status: 400);
        control!('${map['action']}', map['sound'] as String?);
        return _json(res, {'ok': true});
      case '/api/connect':
      case '/api/disconnect':
        final body = await _body(req);
        final map = body == null ? null : jsonDecode(body);
        final id = map is Map ? PlatformId.values.asNameMap()['${map['platform']}'] : null;
        if (id == null) return _json(res, {'error': 'Unknown platform'}, status: 400);
        if (path == '/api/connect') {
          final ch = '${map!['channel'] ?? ''}'.trim();
          if (ch.isEmpty) return _json(res, {'error': 'Type a channel name first'}, status: 400);
          unawaited(connect(id, ch));
        } else {
          unawaited(disconnect(id));
        }
        return _json(res, {'ok': true});
      case '/api/send':
        final body = await _body(req);
        final map = body == null ? null : jsonDecode(body);
        final id = map is Map ? PlatformId.values.asNameMap()['${map['platform']}'] : null;
        final text = map is Map ? '${map['text'] ?? ''}'.trim() : '';
        if (id == null || text.isEmpty || send == null) return _json(res, {'error': 'Nothing to send'}, status: 400);
        try {
          await send!(id, text);
          return await _json(res, {'ok': true});
        } catch (e) {
          return _json(res, {'error': '$e'.replaceFirst('Bad state: ', '')}, status: 400);
        }
      case '/api/mod':
        final body = await _body(req);
        final m = body == null ? null : jsonDecode(body);
        final pid = m is Map ? PlatformId.values.asNameMap()['${m['platform']}'] : null;
        if (pid == null || mod == null || m is! Map) return _json(res, {'error': 'Unknown platform'}, status: 400);
        try {
          await mod!(pid, '${m['action']}',
              duration: (m['duration'] as num?)?.toInt() ?? 600,
              userId: '${m['userId'] ?? ''}',
              userName: '${m['userName'] ?? ''}',
              messageId: '${m['messageId'] ?? ''}');
          return await _json(res, {'ok': true});
        } catch (e) {
          return _json(res, {'error': '$e'.replaceFirst('Bad state: ', '').replaceFirst('Unsupported operation: ', '')}, status: 400);
        }
      case '/api/login':
      case '/api/logout':
        return _json(res, {'error': 'Mod buttons are coming in a Leafious update'}, status: 400);
      case '/api/tiktok/window':
      case '/api/open-settings':
        onOpenSettings?.call();
        return _json(res, {'ok': true});
    }
    return false;
  }

  // ------------------------------------------------------------------ SSE
  void _openStream(HttpResponse res) {
    res.bufferOutput = false;
    // charset=utf-8 matters: without it, any message with an emoji or
    // non-English letters failed to send and dropped ChatLeaf's connection.
    res.headers.contentType = ContentType('text', 'event-stream', charset: 'utf-8');
    res.headers
      ..set('cache-control', 'no-cache')
      ..set('access-control-allow-origin', '*');
    try {
      res.write('retry: 1500\n\n');
      if (_lastShow != null) res.write('data: $_lastShow\n\n');
    } catch (_) {
      return;
    }
    _clients.add(res);
    res.done.then((_) => _clients.remove(res), onError: (_) => _clients.remove(res));
    _ping ??= Timer.periodic(const Duration(seconds: 20), (_) => _raw(': ping\n\n'));
  }

  void _raw(String chunk) {
    for (final c in _clients.toList()) {
      try {
        c.write(chunk);
      } catch (_) {
        _clients.remove(c);
      }
    }
  }

  void publish(Map<String, dynamic> msg) {
    if (_clients.isEmpty) return;
    _raw('data: ${jsonEncode(msg)}\n\n');
  }

  void _bus(String body) {
    Map<String, dynamic>? m;
    try {
      final v = jsonDecode(body);
      if (v is Map<String, dynamic>) m = v;
    } catch (_) {}
    if (m == null) return;
    final kind = m['kind'];
    if (kind == 'show') {
      _lastShow = body;
      final msg = m['msg'];
      if (msg is Map<String, dynamic>) onShow?.call(msg, (m['seconds'] as num?)?.toInt() ?? 12);
    } else if (kind == 'clear') {
      _lastShow = null;
      onClear?.call();
    }
    if (_clients.isNotEmpty) _raw('data: $body\n\n');
  }

  // ------------------------------------------------------- Leafious -> panel
  static String stateName(ConnectionStatus s) => switch (s.phase) {
        ConnectionPhase.connected => 'live',
        ConnectionPhase.connecting || ConnectionPhase.reconnecting => 'connecting',
        ConnectionPhase.error => 'error',
        ConnectionPhase.disconnected => 'off',
      };

  void status(Map<String, dynamic> s) => publish({'kind': 'pstatus', 'status': s});

  void event(LiveEvent e) {
    if (_clients.isEmpty) return;
    final id = '${e.timestamp.microsecondsSinceEpoch}-${_seq++}';
    final p = e.platform.name;
    switch (e) {
      case final ChatEvent c:
        publish({
          'kind': 'pchat',
          'platform': p,
          'id': (c.id == null || c.id!.isEmpty) ? id : c.id,
          'text': c.message,
          if (c.firstMessage) 'firstEver': true,
          'user': {
            'id': c.sender.id,
            'name': c.sender.displayName,
            if (c.sender.username.isNotEmpty) 'handle': c.sender.username,
            if (c.sender.color != null) 'color': c.sender.color,
            if (c.sender.avatarUrl != null) 'avatar': c.sender.avatarUrl,
            if (c.sender.isModerator) 'mod': true,
            if (c.sender.isSubscriber) 'sub': true,
            if (c.sender.isOwner) 'owner': true,
          },
        });
      case final GiftEvent g:
        if (!g.isFinal) return;
        final tiktok = g.platform == PlatformId.tiktok;
        publish({
          'kind': 'pevent',
          'platform': p,
          'id': id,
          'user': g.sender.displayName,
          'label': tiktok ? 'sent ${g.repeatCount}× ${g.giftName}' : 'sent ${g.giftName}',
          'amount': g.amountText ?? '${g.totalCoins} coins',
          if (g.message != null && g.message!.isNotEmpty) 'text': g.message,
          'big': true,
          'group': 'support',
          'recap': tiktok ? '${g.repeatCount}× ${g.giftName}' : (g.amountText ?? g.giftName),
        });
      case final SubscribeEvent s:
        publish({
          'kind': 'pevent', 'platform': p, 'id': id, 'user': s.sender.displayName,
          'label': s.label ?? (s.months > 1 ? 'subscribed (${s.months} months)' : 'subscribed'),
          'big': true, 'group': 'members',
        });
      case final RaidEvent r:
        publish({
          'kind': 'pevent', 'platform': p, 'id': id, 'user': r.sender.displayName,
          'label': 'raided', 'amount': '${r.viewers} viewers', 'big': true, 'group': 'raids',
        });
      case final FollowEvent f:
        publish({'kind': 'pevent', 'platform': p, 'id': id, 'user': f.sender.displayName, 'label': 'followed', 'group': 'follows'});
      case final ShareEvent s:
        publish({'kind': 'pevent', 'platform': p, 'id': id, 'user': s.sender.displayName, 'label': 'shared the stream', 'group': 'follows'});
      case final ViewerCountEvent v:
        publish({'kind': 'pviewers', 'platform': p, 'n': v.viewers});
      case final MessageDeletedEvent d:
        publish({'kind': 'pdelete', 'platform': p, 'id': d.messageId});
      default:
        break;
    }
  }

  // --------------------------------------------------------------- helpers
  /// Same PC, and either no browser Origin (Streamer.bot, scripts) or our own page.
  static bool _trusted(HttpRequest req, {bool allowGet = false}) {
    final ip = req.connectionInfo?.remoteAddress;
    if (ip == null || !ip.isLoopback) return false;
    // a page on some website poking this PC (links, images, scripts)
    if (req.headers.value('sec-fetch-site') == 'cross-site') return false;
    if (allowGet && req.method == 'GET') return true;
    final origin = req.headers.value('origin');
    if (origin == null || origin == 'null') return origin == null;
    final o = Uri.tryParse(origin);
    return o != null && (o.host == '127.0.0.1' || o.host == 'localhost') && o.port == req.connectionInfo!.localPort;
  }

  static Future<String?> _body(HttpRequest req) async {
    try {
      final bytes = <int>[];
      await for (final chunk in req) {
        bytes.addAll(chunk);
        if (bytes.length > 1 << 20) return null;
      }
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _json(HttpResponse res, Object body, {int status = 200}) async {
    res.statusCode = status;
    res.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    res.headers.set('cache-control', 'no-store');
    res.add(utf8.encode(jsonEncode(body)));
    await res.close();
    return true;
  }

  Future<void> close() async {
    _ping?.cancel();
    _ping = null;
    for (final c in _clients.toList()) {
      try {
        await c.close();
      } catch (_) {}
    }
    _clients.clear();
  }
}
