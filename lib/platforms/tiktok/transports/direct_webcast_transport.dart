import '../../../core/live_event.dart';
import 'tiktok_transport.dart';

/// Direct connection to TikTok's Webcast push socket (milestone 2).
///
/// Flow, as implemented by TikTok-Live-Connector / TikTokLive:
///  1. Resolve room id: GET https://www.tiktok.com/@{user}/live and read the
///     room id from the embedded page state (fallback: TikTok API, then the
///     sign server's room lookup).
///  2. Ask a sign server (Euler `webcast/fetch`) for a signed WebSocket URL +
///     params + cookies. Signing needs TikTok's obfuscated JS, which is why
///     every tool (Tikfinity included) uses a sign server.
///  3. Open the socket; each binary frame is a PushFrame → gzipped
///     WebcastResponse → messages (decoded by WebcastDecoder, shared with the
///     relay transport).
///  4. Reply with an "ack" PushFrame when `needsAck` is set, and send an "hb"
///     heartbeat PushFrame every ~10 s (ProtoWriter covers both).
///
/// Left unimplemented on purpose: the relay already works on all three
/// platforms, and this path breaks whenever TikTok changes signing. Building
/// it is worthwhile once we want to cut relay costs or add authenticated
/// features (sending chat, mod actions).
class DirectWebcastTransport implements TikTokTransport {
  @override
  String get name => 'Direct (experimental)';

  @override
  Future<void> open({
    required String uniqueId,
    required Map<String, String> secrets,
    required void Function(LiveEvent event) onEvent,
    required void Function(TransportClosed closed) onClosed,
  }) {
    throw UnimplementedError('Direct TikTok transport is planned for milestone 2.');
  }

  @override
  Future<void> close() async {}
}
