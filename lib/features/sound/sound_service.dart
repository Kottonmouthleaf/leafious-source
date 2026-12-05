import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/app_log.dart';
import '../../core/app_paths.dart';
import '../audio/audio_out.dart';

class SoundInfo {
  const SoundInfo(this.id, this.label, this.emoji, {this.path});
  final String id;
  final String label;
  final String emoji;

  /// Set for your own sounds (a file in the custom sounds folder).
  final String? path;
  bool get custom => path != null;
}

/// Alert sounds: a built-in pack (assets/sounds) + your own .wav/.mp3 files.
class SoundService {
  static const builtIn = [
    SoundInfo('coin', 'Coin', '🪙'),
    SoundInfo('coins', 'Coin shower', '💰'),
    SoundInfo('chaching', 'Cha-ching', '🤑'),
    SoundInfo('sparkle', 'Sparkle', '✨'),
    SoundInfo('fanfare', 'Fanfare', '🎺'),
    SoundInfo('epic', 'Epic drumroll', '🥁'),
    SoundInfo('levelup', 'Level up', '🆙'),
    SoundInfo('powerup', 'Power up', '⚡'),
    SoundInfo('cheer', 'Crowd cheer', '🙌'),
    SoundInfo('airhorn', 'Air horn', '📯'),
    SoundInfo('heart', 'Heart pop', '💖'),
    SoundInfo('whoosh', 'Whoosh + boom', '💥'),
    SoundInfo('laser', 'Laser', '🔫'),
    SoundInfo('chime', 'Chime', '🔔'),
    SoundInfo('dingdong', 'Ding-dong', '🚪'),
    SoundInfo('bell', 'Bell', '🛎️'),
    SoundInfo('pop', 'Pop', '🫧'),
  ];

  static List<SoundInfo> custom = [];
  static List<SoundInfo> get library => [...builtIn, ...custom];

  static SoundInfo info(String id) =>
      library.firstWhere((s) => s.id == id, orElse: () => builtIn.firstWhere((s) => s.id == 'chime'));

  /// Folder where people drop their own sounds.
  static Future<String> customFolder() async {
    final sep = Platform.pathSeparator;
    final dir = Platform.isWindows
        ? '${Platform.environment['LOCALAPPDATA'] ?? (await getApplicationSupportDirectory()).path}${sep}${AppPaths.folder}${sep}My Sounds'
        : '${(await getApplicationSupportDirectory()).path}${sep}My Sounds';
    Directory(dir).createSync(recursive: true);
    return dir;
  }

  /// Re-reads the custom folder (.wav / .mp3).
  static Future<void> scanCustom() async {
    try {
      final dir = Directory(await customFolder());
      final files = dir.listSync().whereType<File>().where((f) {
        final n = f.path.toLowerCase();
        return n.endsWith('.wav') || n.endsWith('.mp3');
      }).toList()
        ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      custom = [
        for (final f in files)
          SoundInfo('custom:${f.uri.pathSegments.last}', _pretty(f.uri.pathSegments.last), '🎧', path: f.path),
      ];
    } catch (e) {
      AppLog.i('sound: custom folder scan failed ($e)');
    }
  }

  static String _pretty(String file) {
    final base = Uri.decodeComponent(file).replaceAll(RegExp(r'\.(wav|mp3)$', caseSensitive: false), '');
    final words = base.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    return words.isEmpty ? file : words[0].toUpperCase() + words.substring(1);
  }

  double volume = 0.8;
  bool enabled = true;
  int _playing = 0;

  Future<void> play(String id) async {
    if (!enabled || _playing >= 4) return;
    final sound = info(id);
    _playing++;
    AppLog.i('sound: play ${sound.id}');
    try {
      final path = sound.path ?? await AudioOut.assetFile('sounds/${sound.id}.wav');
      await AudioOut.instance.playFile(path, volume: volume);
    } catch (e, s) {
      AppLog.e('sound: ${sound.id} failed: $e', s);
    } finally {
      _playing--;
    }
  }
}
