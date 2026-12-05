import '../platforms/kick/kick_connector.dart';
import '../platforms/tiktok/tiktok_connector.dart';
import '../platforms/twitch/twitch_connector.dart';
import '../platforms/velora/velora_connector.dart';
import '../platforms/youtube/youtube_connector.dart';
import 'live_event.dart';
import 'platform_connector.dart';

/// Describes a platform the app can connect to.
class PlatformDescriptor {
  const PlatformDescriptor({
    required this.id,
    required this.available,
    required this.create,
    this.channelHint = 'username',
    this.requiredSecrets = const [],
  });

  final PlatformId id;

  /// False = shown in the UI as "coming soon".
  final bool available;
  final PlatformConnector Function() create;
  final String channelHint;
  final List<SecretField> requiredSecrets;
}

class SecretField {
  const SecretField(this.key, this.label, {this.help});
  final String key;
  final String label;
  final String? help;
}

/// Single place to plug in new platforms.
class PlatformRegistry {
  static final List<PlatformDescriptor> all = [
    PlatformDescriptor(
      id: PlatformId.tiktok,
      available: true,
      create: TikTokConnector.new,
      channelHint: 'TikTok username',
      // No keys needed: the built-in connection works out of the box.
    ),
    PlatformDescriptor(id: PlatformId.twitch, available: true, create: TwitchConnector.new, channelHint: 'Twitch channel name'),
    PlatformDescriptor(id: PlatformId.youtube, available: true, create: YouTubeConnector.new, channelHint: '@YouTube handle or stream link'),
    PlatformDescriptor(id: PlatformId.kick, available: true, create: KickConnector.new, channelHint: 'Kick channel name'),
    PlatformDescriptor(id: PlatformId.velora, available: true, create: VeloraConnector.new, channelHint: 'Velora username'),
  ];

  static PlatformDescriptor of(PlatformId id) => all.firstWhere((p) => p.id == id);

}
