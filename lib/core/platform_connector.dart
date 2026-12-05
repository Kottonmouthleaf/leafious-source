import 'dart:async';

import 'live_event.dart';

enum ConnectionPhase { disconnected, connecting, connected, reconnecting, error }

class ConnectionStatus {
  const ConnectionStatus(this.phase, {this.message});
  final ConnectionPhase phase;
  final String? message;

  static const disconnected = ConnectionStatus(ConnectionPhase.disconnected);

  bool get isActive =>
      phase == ConnectionPhase.connected ||
      phase == ConnectionPhase.connecting ||
      phase == ConnectionPhase.reconnecting;
}

/// Settings a connector needs. Each platform reads the keys it cares about,
/// so adding a platform never changes this class.
class ConnectorConfig {
  const ConnectorConfig({required this.channel, this.secrets = const {}, this.options = const {}});

  /// Channel / creator handle to watch (TikTok `@uniqueId`, Twitch login …).
  final String channel;

  /// API keys / tokens, e.g. `{'eulerApiKey': '…'}`.
  final Map<String, String> secrets;
  final Map<String, Object?> options;
}

/// Contract every platform implements. The rest of the app depends only on
/// this, so adding YouTube/Twitch/Kick means writing one new class and
/// registering it in [PlatformRegistry].
abstract class PlatformConnector {
  PlatformId get platform;

  /// Stream of normalised events. Broadcast; survives reconnects.
  Stream<LiveEvent> get events;

  /// Connection state changes, for the UI.
  Stream<ConnectionStatus> get status;
  ConnectionStatus get currentStatus;

  /// Whether this platform can send chat messages back (needs auth).
  bool get canSendChat => false;

  Future<void> connect(ConnectorConfig config);
  Future<void> disconnect();

  Future<void> sendChat(String message) =>
      Future.error(UnsupportedError('${platform.label} chat sending is not available yet'));

  /// Mod buttons: 'timeout' (seconds in [duration]), 'ban', 'unban', 'delete'.
  Future<void> moderate(String action, {int duration = 600, String userId = '', String userName = '', String messageId = ''}) =>
      Future.error(UnsupportedError('${platform.label} has no mod buttons'));

  Future<void> dispose();
}
