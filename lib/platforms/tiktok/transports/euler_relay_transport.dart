import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/live_event.dart';
import '../webcast_decoder.dart';
import 'tiktok_transport.dart';

/// Connects through Euler Stream's managed TikTok LIVE WebSocket.
///
/// Euler (by the maintainers of TikTok-Live-Connector, the library behind
/// Tikfinity's approach) keeps the TikTok connection alive server-side and
/// forwards the raw Webcast protobuf frames to us. We decode them locally
/// with [WebcastDecoder].
///
/// Auth: `apiKey` for personal/dev use. For a store release, the app should
/// fetch a short-lived `jwtKey` from our own backend instead of shipping a
/// key inside the app (see README → "Before App Store release").
class EulerRelayTransport implements TikTokTransport {
  EulerRelayTransport({this.host = 'ws.eulerstream.com', this.decoder = const WebcastDecoder()});

  final String host;
  final WebcastDecoder decoder;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  bool _closedByUs = false;

  @override
  String get name => 'Euler Stream relay';

  @override
  Future<void> open({
    required String uniqueId,
    required Map<String, String> secrets,
    required void Function(LiveEvent event) onEvent,
    required void Function(TransportClosed closed) onClosed,
  }) async {
    final apiKey = secrets['eulerApiKey']?.trim() ?? '';
    final jwt = secrets['eulerJwt']?.trim() ?? '';
    if (apiKey.isEmpty && jwt.isEmpty) {
      throw StateError('Add your Euler Stream API key in Settings first.');
    }

    final uri = Uri(
      scheme: 'wss',
      host: host,
      queryParameters: {
        'uniqueId': uniqueId,
        if (jwt.isNotEmpty) 'jwtKey': jwt else 'apiKey': apiKey,
      },
    );

    _closedByUs = false;
    final channel = IOWebSocketChannel.connect(uri, pingInterval: const Duration(seconds: 20));
    _channel = channel;
    await channel.ready;

    var sawRoomInfo = false;
    _sub = channel.stream.listen(
      (data) {
        if (data is String) {
          // Some relay builds send JSON (errors, room info). Be tolerant.
          final e = _decodeJson(data);
          if (e != null) onEvent(e);
          return;
        }
        final bytes = data as List<int>;
        final decoded = decoder.decodeFrame(bytes);
        if (!sawRoomInfo) {
          sawRoomInfo = true;
          // First message is room info; announce the connection even if we
          // don't model every room-info field yet.
          onEvent(RoomInfoEvent(platform: PlatformId.tiktok, title: '@$uniqueId'));
        }
        decoded.events.forEach(onEvent);
      },
      onError: (Object err) {
        if (_closedByUs) return;
        onClosed(TransportClosed(reason: 'Socket error: $err', retry: true));
      },
      onDone: () {
        if (_closedByUs) return;
        onClosed(_interpretClose(channel.closeCode, channel.closeReason));
      },
      cancelOnError: true,
    );
  }

  LiveEvent? _decodeJson(String text) {
    try {
      final obj = jsonDecode(text);
      if (obj is Map<String, dynamic>) {
        final room = obj['roomInfo'] ?? obj['room_info'] ?? obj['data'];
        if (room is Map<String, dynamic>) {
          return RoomInfoEvent(
            platform: PlatformId.tiktok,
            roomId: '${room['id'] ?? room['roomId'] ?? ''}',
            title: room['title'] as String?,
            data: room,
          );
        }
      }
    } catch (_) {/* not JSON */}
    return RawEvent(platform: PlatformId.tiktok, name: 'relay: ${text.length > 120 ? text.substring(0, 120) : text}');
  }

  /// Maps Euler's documented close codes to user-facing messages.
  static TransportClosed _interpretClose(int? code, String? reason) {
    String msg(String m) => reason == null || reason.isEmpty ? m : '$m ($reason)';
    return switch (code) {
      4404 => TransportClosed(code: code, reason: msg('That user is not live right now'), retry: false),
      4005 => TransportClosed(code: code, reason: msg('The stream ended'), retry: false),
      4401 => TransportClosed(code: code, reason: msg('Euler API key was rejected'), retry: false),
      4400 => TransportClosed(code: code, reason: msg('Invalid username or key'), retry: false),
      4403 => TransportClosed(code: code, reason: msg('Key has no access to this creator'), retry: false),
      4429 => TransportClosed(
          code: code,
          reason: msg('Too many connections – slowing down'),
          retry: true,
          retryAfter: const Duration(seconds: 30)),
      4555 => TransportClosed(
          code: code, reason: msg('8-hour session limit reached – reconnecting'), retry: true, retryAfter: Duration.zero),
      4006 => TransportClosed(code: code, reason: msg('No events for a while – reconnecting'), retry: true),
      4500 || 4556 || 4557 || 1011 => TransportClosed(code: code, reason: msg('TikTok/relay error'), retry: true),
      1000 => TransportClosed(code: code, reason: msg('Connection closed'), retry: false),
      _ => TransportClosed(code: code, reason: msg('Connection lost'), retry: true),
    };
  }

  @override
  Future<void> close() async {
    _closedByUs = true;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close(1000);
    _channel = null;
  }
}
