import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/app_log.dart';

class Tip {
  Tip({required this.source, required this.name, required this.amount, required this.amountText, this.message = ''});
  final String source; // StreamElements / Streamlabs
  final String name;
  final double amount;
  final String amountText;
  final String message;
}

/// Donations / tips from StreamElements and Streamlabs, read live with the
/// streamer's own token (pasted once in Settings).
class TipsClient {
  TipsClient(this.onTip, this.onStatus);
  final void Function(Tip tip) onTip;
  final void Function(String source, String status) onStatus;

  WebSocketChannel? _se, _sl;
  Timer? _slPing, _seRetry, _slRetry;
  String _seToken = '', _slToken = '';

  void start({String streamElementsJwt = '', String streamlabsToken = ''}) {
    stop();
    _seToken = streamElementsJwt.trim();
    _slToken = streamlabsToken.trim();
    if (_seToken.isNotEmpty) _connectSE();
    if (_slToken.isNotEmpty) _connectSL();
  }

  // ------------------------------------------------- StreamElements (Astro)
  void _connectSE() {
    try {
      final ws = IOWebSocketChannel.connect(Uri.parse('wss://astro.streamelements.com'), connectTimeout: const Duration(seconds: 10));
      _se = ws;
      ws.sink.add(jsonEncode({
        'type': 'subscribe',
        'nonce': 'leafious-${DateTime.now().millisecondsSinceEpoch}',
        'data': {'topic': 'channel.tips', 'token': _seToken, 'token_type': 'jwt'},
      }));
      ws.stream.listen((raw) {
        try {
          final m = jsonDecode('$raw') as Map<String, dynamic>;
          if (m['type'] == 'response') {
            final err = m['error'];
            onStatus('StreamElements', err == null ? 'connected' : 'problem: ${m['data']?['message'] ?? err}');
          } else if (m['type'] == 'message' && m['topic'] == 'channel.tips') {
            final d = (m['data'] as Map?) ?? const {};
            final don = (d['donation'] as Map?) ?? d;
            final user = (don['user'] as Map?) ?? const {};
            final amount = (don['amount'] as num?)?.toDouble() ?? 0;
            final cur = '${don['currency'] ?? ''}';
            onTip(Tip(
              source: 'StreamElements',
              name: '${user['username'] ?? don['username'] ?? 'Someone'}',
              amount: amount,
              amountText: '${amount.toStringAsFixed(amount % 1 == 0 ? 0 : 2)} $cur'.trim(),
              message: '${don['message'] ?? ''}',
            ));
          }
        } catch (_) {}
      }, onDone: () {
        if (identical(_se, ws)) _retrySE();
      }, onError: (_) {
        if (identical(_se, ws)) _retrySE();
      });
    } catch (e) {
      _retrySE();
    }
  }

  void _retrySE() {
    _se = null;
    if (_seToken.isEmpty) return;
    onStatus('StreamElements', 'reconnecting…');
    _seRetry?.cancel();
    _seRetry = Timer(const Duration(seconds: 15), _connectSE);
  }

  // --------------------------------------------- Streamlabs (socket.io v2)
  void _connectSL() {
    try {
      final ws = IOWebSocketChannel.connect(
        Uri.parse('wss://sockets.streamlabs.com/socket.io/?token=${Uri.encodeComponent(_slToken)}&EIO=3&transport=websocket'),
        connectTimeout: const Duration(seconds: 10),
      );
      _sl = ws;
      ws.stream.listen((raw) {
        final f = '$raw';
        if (f.startsWith('0')) {
          final iv = (jsonDecode(f.substring(1))['pingInterval'] as num?)?.toInt() ?? 25000;
          _slPing?.cancel();
          _slPing = Timer.periodic(Duration(milliseconds: iv), (_) => _sl?.sink.add('2'));
          onStatus('Streamlabs', 'connected');
        } else if (f.startsWith('42')) {
          try {
            final list = jsonDecode(f.substring(2)) as List;
            final ev = list.length > 1 ? list[1] as Map : const {};
            if (ev['type'] != 'donation') return;
            for (final d in (ev['message'] as List? ?? const [])) {
              final m = d as Map;
              final amount = double.tryParse('${m['amount']}') ?? 0;
              onTip(Tip(
                source: 'Streamlabs',
                name: '${m['name'] ?? 'Someone'}',
                amount: amount,
                amountText: '${m['formatted_amount'] ?? amount}',
                message: '${m['message'] ?? ''}',
              ));
            }
          } catch (_) {}
        } else if (f.startsWith('44')) {
          onStatus('Streamlabs', 'problem: the socket token was refused');
        }
      }, onDone: () {
        if (identical(_sl, ws)) _retrySL();
      }, onError: (_) {
        if (identical(_sl, ws)) _retrySL();
      });
    } catch (e) {
      _retrySL();
    }
  }

  void _retrySL() {
    _sl = null;
    _slPing?.cancel();
    if (_slToken.isEmpty) return;
    onStatus('Streamlabs', 'reconnecting…');
    _slRetry?.cancel();
    _slRetry = Timer(const Duration(seconds: 15), _connectSL);
  }

  void stop() {
    final se = _se, sl = _sl;
    _seToken = '';
    _slToken = '';
    _se = null;
    _sl = null;
    _slPing?.cancel();
    _seRetry?.cancel();
    _slRetry?.cancel();
    try {
      se?.sink.close();
      sl?.sink.close();
    } catch (_) {}
    AppLog.i('tips: stopped');
  }
}
