import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/app_log.dart';

/// OBS Studio remote control over obs-websocket v5 (built into OBS 28+).
/// OBS: Tools → WebSocket Server Settings → Enable, note port + password.
class ObsClient {
  String host = '127.0.0.1';
  int port = 4455;
  String password = '';

  WebSocketChannel? _ws;
  Completer<void>? _ready;
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  int _seq = 0;
  String? lastError;

  bool get connected => _ready?.isCompleted == true && _ws != null && lastError == null;

  /// Connects (or reuses the connection). Throws a readable message on failure.
  Future<void> ensure() async {
    if (_ws != null && _ready != null) return _ready!.future.timeout(const Duration(seconds: 8));
    final ready = _ready = Completer<void>();
    lastError = null;
    try {
      final ws = IOWebSocketChannel.connect(Uri.parse('ws://$host:$port'), connectTimeout: const Duration(seconds: 5));
      _ws = ws;
      await ws.ready;
      ws.stream.listen(_onMessage, onDone: _closed, onError: (_) => _closed());
    } catch (e) {
      _closed();
      throw StateError('OBS is not reachable on $host:$port. In OBS: Tools → WebSocket Server Settings → Enable.');
    }
    return ready.future.timeout(const Duration(seconds: 8), onTimeout: () {
      _closed();
      throw StateError('OBS did not answer. Check the WebSocket port and password.');
    });
  }

  void _send(Map<String, dynamic> m) => _ws?.sink.add(jsonEncode(m));

  void _onMessage(dynamic raw) {
    Map<String, dynamic> m;
    try {
      m = jsonDecode('$raw') as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final op = m['op'];
    final d = (m['d'] as Map?)?.cast<String, dynamic>() ?? const {};
    switch (op) {
      case 0: // Hello
        final auth = d['authentication'] as Map?;
        String? token;
        if (auth != null) {
          if (password.isEmpty) {
            lastError = 'OBS wants a password. Copy it from Tools → WebSocket Server Settings → Show Connect Info.';
            _fail(lastError!);
            return;
          }
          final secret = base64.encode(sha256.convert(utf8.encode(password + '${auth['salt']}')).bytes);
          token = base64.encode(sha256.convert(utf8.encode(secret + '${auth['challenge']}')).bytes);
        }
        _send({
          'op': 1,
          'd': {'rpcVersion': 1, 'eventSubscriptions': 0, if (token != null) 'authentication': token},
        });
      case 2: // Identified
        AppLog.i('obs: connected');
        if (!(_ready?.isCompleted ?? true)) _ready!.complete();
      case 7: // RequestResponse
        final c = _pending.remove('${d['requestId']}');
        if (c == null) return;
        final status = (d['requestStatus'] as Map?) ?? const {};
        if (status['result'] == true) {
          c.complete(((d['responseData'] as Map?) ?? const {}).cast<String, dynamic>());
        } else {
          c.completeError(StateError('${status['comment'] ?? 'OBS refused (code ${status['code']})'}'));
        }
    }
  }

  void _fail(String why) {
    if (!(_ready?.isCompleted ?? true)) _ready!.completeError(StateError(why));
    _ws?.sink.close();
  }

  void _closed() {
    final wasReady = _ready?.isCompleted ?? false;
    _ws = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(StateError('OBS connection closed'));
    }
    _pending.clear();
    if (!(_ready?.isCompleted ?? true)) {
      _ready!.completeError(StateError(lastError ?? 'OBS closed the connection (wrong password?)'));
    }
    _ready = null;
    if (wasReady) AppLog.i('obs: disconnected');
  }

  Future<Map<String, dynamic>> request(String type, [Map<String, dynamic>? data]) async {
    await ensure();
    final id = 'ld${_seq++}';
    final c = _pending[id] = Completer<Map<String, dynamic>>();
    _send({
      'op': 6,
      'd': {'requestType': type, 'requestId': id, if (data != null) 'requestData': data},
    });
    return c.future.timeout(const Duration(seconds: 8), onTimeout: () {
      _pending.remove(id);
      throw StateError('OBS did not answer $type');
    });
  }

  Future<List<String>> scenes() async {
    final r = await request('GetSceneList');
    return [for (final s in (r['scenes'] as List? ?? const [])) '${(s as Map)['sceneName']}'].reversed.toList();
  }

  Future<String> currentScene() async {
    final r = await request('GetCurrentProgramScene');
    return '${r['currentProgramSceneName'] ?? r['sceneName'] ?? ''}';
  }

  Future<List<String>> sources(String scene) async {
    final r = await request('GetSceneItemList', {'sceneName': scene});
    return [for (final s in (r['sceneItems'] as List? ?? const [])) '${(s as Map)['sourceName']}'];
  }

  Future<void> setScene(String scene) => request('SetCurrentProgramScene', {'sceneName': scene});

  /// mode: 0 hide, 1 show, 2 toggle. Empty [scene] = the scene on air.
  Future<void> setSource(String source, String scene, int mode) async {
    final sc = scene.trim().isEmpty ? await currentScene() : scene.trim();
    final idRes = await request('GetSceneItemId', {'sceneName': sc, 'sourceName': source});
    final itemId = idRes['sceneItemId'];
    var enabled = mode == 1;
    if (mode == 2) {
      final cur = await request('GetSceneItemEnabled', {'sceneName': sc, 'sceneItemId': itemId});
      enabled = cur['sceneItemEnabled'] != true;
    }
    await request('SetSceneItemEnabled', {'sceneName': sc, 'sceneItemId': itemId, 'sceneItemEnabled': enabled});
  }

  /// Changes what a Text (GDI+ / FreeType) source says.
  Future<void> setText(String source, String text) =>
      request('SetInputSettings', {'inputName': source, 'inputSettings': {'text': text}, 'overlay': true});

  /// Filters on a source. mode: 0 off, 1 on, 2 toggle.
  Future<List<String>> filters(String source) async {
    final r = await request('GetSourceFilterList', {'sourceName': source});
    return [for (final f in (r['filters'] as List? ?? const [])) '${f['filterName']}'];
  }

  Future<void> setFilter(String source, String filter, int mode) async {
    var on = mode == 1;
    if (mode == 2) {
      final cur = await request('GetSourceFilter', {'sourceName': source, 'filterName': filter});
      on = cur['filterEnabled'] != true;
    }
    await request('SetSourceFilterEnabled', {'sourceName': source, 'filterName': filter, 'filterEnabled': on});
  }

  /// Audio inputs. mode: 0 unmute, 1 mute, 2 toggle.
  Future<List<String>> inputs() async {
    final r = await request('GetInputList');
    return [for (final i in (r['inputs'] as List? ?? const [])) '${i['inputName']}'];
  }

  Future<void> setMute(String input, int mode) => mode == 2
      ? request('ToggleInputMute', {'inputName': input})
      : request('SetInputMute', {'inputName': input, 'inputMuted': mode == 1});

  /// what: record / stream / replay / virtualcam. mode: 0 stop, 1 start, 2 toggle.
  /// For replay, start/toggle saves the replay buffer.
  Future<void> output(String what, int mode) {
    final name = switch (what) { 'stream' => 'Stream', 'virtualcam' => 'VirtualCam', 'replay' => 'ReplayBuffer', _ => 'Record' };
    if (what == 'replay' && mode != 0) return request('SaveReplayBuffer');
    return request('${const ['Stop', 'Start', 'Toggle'][mode.clamp(0, 2)]}$name');
  }

  Future<void> close() async {
    try {
      await _ws?.sink.close();
    } catch (_) {}
    _closed();
  }
}
