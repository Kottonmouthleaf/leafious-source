import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// VTube Studio Public API (ws://localhost:8001). The first time, VTube
/// Studio shows a pop-up asking to allow "Leafious"; the token is kept.
class VTubeClient {
  int port = 8001;
  String token = '';
  void Function(String token)? onToken;

  WebSocketChannel? _ws;
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  int _seq = 0;
  bool _authed = false;

  Future<Map<String, dynamic>> _call(String type, [Map<String, dynamic>? data]) async {
    if (_ws == null) {
      final ws = IOWebSocketChannel.connect(Uri.parse('ws://127.0.0.1:$port'), connectTimeout: const Duration(seconds: 4));
      try {
        await ws.ready;
      } catch (_) {
        throw StateError('VTube Studio is not running, or its API is off (Settings → Start API).');
      }
      _ws = ws;
      ws.stream.listen((raw) {
        try {
          final m = jsonDecode('$raw') as Map<String, dynamic>;
          final c = _pending.remove('${m['requestID']}');
          if (c == null) return;
          final d = (m['data'] as Map?)?.cast<String, dynamic>() ?? const {};
          if (m['messageType'] == 'APIError') {
            c.completeError(StateError('${d['message'] ?? 'VTube Studio error'}'));
          } else {
            c.complete(d);
          }
        } catch (_) {}
      }, onDone: _reset, onError: (_) => _reset());
    }
    final id = 'lf${_seq++}';
    final c = _pending[id] = Completer<Map<String, dynamic>>();
    _ws!.sink.add(jsonEncode({
      'apiName': 'VTubeStudioPublicAPI',
      'apiVersion': '1.0',
      'requestID': id,
      'messageType': type,
      if (data != null) 'data': data,
    }));
    return c.future.timeout(const Duration(seconds: 60), onTimeout: () {
      _pending.remove(id);
      throw StateError('VTube Studio did not answer');
    });
  }

  void _reset() {
    _ws = null;
    _authed = false;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(StateError('VTube Studio closed the connection'));
    }
    _pending.clear();
  }

  static const _plugin = {'pluginName': 'Leafious', 'pluginDeveloper': '4Leaf Software & Development'};

  Future<void> _auth() async {
    if (_authed) return;
    if (token.isEmpty) {
      final t = await _call('AuthenticationTokenRequest', _plugin); // VTube Studio asks the streamer
      token = '${t['authenticationToken'] ?? ''}';
      onToken?.call(token);
    }
    final r = await _call('AuthenticationRequest', {..._plugin, 'authenticationToken': token});
    if (r['authenticated'] != true) {
      token = '';
      onToken?.call('');
      throw StateError('VTube Studio said no. Press "Connect" again and click Allow in VTube Studio.');
    }
    _authed = true;
  }

  Future<List<String>> hotkeys() async {
    await _auth();
    final r = await _call('HotkeysInCurrentModelRequest');
    return [for (final h in (r['availableHotkeys'] as List? ?? const [])) '${(h as Map)['name']}'];
  }

  /// [hotkey]: its name (as shown in VTube Studio) or id.
  Future<void> trigger(String hotkey) async {
    await _auth();
    await _call('HotkeyTriggerRequest', {'hotkeyID': hotkey});
  }

  Future<void> close() async {
    try {
      await _ws?.sink.close();
    } catch (_) {}
    _reset();
  }
}
