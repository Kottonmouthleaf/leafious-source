import 'dart:async';

import '../../../core/live_event.dart';

/// Why a transport stopped, and whether reconnecting makes sense.
class TransportClosed {
  const TransportClosed({required this.reason, required this.retry, this.retryAfter, this.code});
  final String reason;
  final bool retry;
  final Duration? retryAfter;
  final int? code;
}

/// A way of getting TikTok LIVE events into the app.
///
/// TikTok has no public LIVE events API, so every route is unofficial:
///  * [EulerRelayTransport] – managed relay at wss://ws.eulerstream.com.
///    TikTok signing, captchas and protocol churn are handled server-side.
///    Works identically on Android, iOS and Windows. (Default.)
///  * [DirectWebcastTransport] – the app talks to TikTok's own Webcast push
///    socket and only asks a sign server for the signed URL. Fewer hops,
///    more maintenance. Scaffolded for a later milestone.
abstract class TikTokTransport {
  String get name;

  /// Opens the connection. Completes once the socket is open; throws on
  /// failure. Events and the eventual close are delivered via callbacks.
  Future<void> open({
    required String uniqueId,
    required Map<String, String> secrets,
    required void Function(LiveEvent event) onEvent,
    required void Function(TransportClosed closed) onClosed,
  });

  Future<void> close();
}
