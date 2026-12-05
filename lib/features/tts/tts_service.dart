import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';

import '../../core/app_log.dart';
import '../audio/audio_out.dart';
import 'kokoro.dart';

class TtsSettings {
  TtsSettings({
    this.enabled = true,
    this.engine = 'natural',
    this.voice = Kokoro.defaultVoiceId,
    this.readChat = false,
    this.chatTemplate = '{nickname} says {comment}',
    this.followersOnly = false,
    this.skipCommands = true,
    this.maxLength = 140,
    this.rate = 0.5,
    this.volume = 1.0,
    this.pitch = 1.0,
  });

  bool enabled;

  /// 'natural' (on-device Kokoro voices) or 'device' (the OS voice).
  String engine;
  String voice;
  bool readChat;
  String chatTemplate;
  bool followersOnly;
  bool skipCommands;
  int maxLength;
  double rate; // 0.1 .. 1.0, 0.5 = normal
  double volume; // 0 .. 1
  double pitch; // 0.5 .. 2.0, 1 = normal

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'engine': engine,
        'voice': voice,
        'readChat': readChat,
        'chatTemplate': chatTemplate,
        'followersOnly': followersOnly,
        'skipCommands': skipCommands,
        'maxLength': maxLength,
        'rate': rate,
        'volume': volume,
        'pitch': pitch,
      };

  factory TtsSettings.fromJson(Map<String, dynamic> j) => TtsSettings(
        enabled: j['enabled'] as bool? ?? true,
        engine: j['engine'] as String? ?? 'natural',
        voice: (j['voice'] as String?)?.startsWith('kokoro:') == true ? j['voice'] as String : Kokoro.defaultVoiceId,
        readChat: j['readChat'] as bool? ?? false,
        chatTemplate: j['chatTemplate'] as String? ?? '{nickname} says {comment}',
        followersOnly: j['followersOnly'] as bool? ?? false,
        skipCommands: j['skipCommands'] as bool? ?? true,
        maxLength: (j['maxLength'] as num?)?.toInt() ?? 140,
        rate: (j['rate'] as num?)?.toDouble() ?? 0.5,
        volume: (j['volume'] as num?)?.toDouble() ?? 1.0,
        pitch: (j['pitch'] as num?)?.toDouble() ?? 1.0,
      );
}

/// Text-to-speech with a short queue so a busy chat never falls behind.
/// Natural voices first; if the internet voice service fails, it quietly
/// falls back to the device voice so alerts are never silent.
class TtsService {
  FlutterTts? _device;
  final Queue<String> _queue = Queue();
  bool _speaking = false;
  int _naturalFailures = 0;
  TtsSettings settings = TtsSettings();

  /// Shown in the UI when natural voices aren't working.
  String? naturalProblem;

  static const _maxQueue = 12;

  Future<void> init() async {}

  void say(String text) {
    if (!settings.enabled || text.trim().isEmpty) return;
    var t = text.trim();
    if (t.length > settings.maxLength) t = '${t.substring(0, settings.maxLength)}…';
    _queue.add(t);
    while (_queue.length > _maxQueue) {
      _queue.removeFirst();
    }
    unawaited(_pump());
  }

  /// Lines waiting to be spoken.
  int get queued => _queue.length;

  /// Mobile mode: puts an important line (big gift, goal) at the front.
  void sayFirst(String text) {
    if (!settings.enabled || text.trim().isEmpty) return;
    var t = text.trim();
    if (t.length > settings.maxLength) t = '${t.substring(0, settings.maxLength)}…';
    _queue.addFirst(t);
    while (_queue.length > _maxQueue) {
      _queue.removeLast();
    }
    unawaited(_pump());
  }

  /// Mobile mode: drop whatever is waiting (lock-screen "Skip").
  void clearQueue() => _queue.clear();

  /// Plays a sample in a specific voice (voice picker preview).
  void preview(String voiceId) {
    final v = Kokoro.byId(voiceId);
    _queue.clear();
    say("Hi, I'm ${v.name}! Thanks for the follow, and welcome to the stream.");
  }

  Future<void> _pump() async {
    if (_speaking) return;
    _speaking = true;
    try {
      while (_queue.isNotEmpty) {
        final next = _queue.removeFirst();
        if (settings.engine == 'natural' && _naturalFailures < 3) {
          if (await _speakNatural(next)) continue;
        }
        await _speakDevice(next);
      }
    } finally {
      _speaking = false;
    }
  }

  Future<bool> _speakNatural(String text) async {
    if (await Kokoro.installedDir() == null) return false; // not downloaded yet
    final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}leafious_tts_${DateTime.now().microsecondsSinceEpoch}.wav');
    try {
      AppLog.i('tts: natural ${Kokoro.byId(settings.voice).name} "${text.length > 40 ? text.substring(0, 40) : text}"');
      await Kokoro.synthesize(
        text: text,
        voiceId: settings.voice,
        speed: (0.5 + settings.rate).clamp(0.6, 1.6),
        wavPath: file.path,
      );
      await AudioOut.instance.playFile(file.path, volume: settings.volume);
      _naturalFailures = 0;
      naturalProblem = null;
      return true;
    } catch (e) {
      _naturalFailures++;
      AppLog.i('tts: natural voice failed ($_naturalFailures): $e');
      if (_naturalFailures >= 3) {
        naturalProblem = 'Natural voices hit a problem, so Leafious is using the device voice for now.';
        Timer(const Duration(minutes: 2), () => _naturalFailures = 0);
      }
      return false;
    } finally {
      try {
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _speakDevice(String text) async {
    try {
      final mobile = Platform.isAndroid || Platform.isIOS;
      var tts = _device;
      if (tts == null) {
        tts = _device = FlutterTts();
        if (mobile) await _mobileVoiceSetup(tts);
      }
      AppLog.i('tts: device voice');
      await tts.setSpeechRate(settings.rate);
      await tts.setVolume(settings.volume);
      await tts.setPitch(settings.pitch);
      await tts.speak(text);
      // Approximate speaking time so queued lines don't talk over each other.
      // (On phones speak() already waits until the line is finished.)
      if (!mobile) await Future<void>.delayed(Duration(milliseconds: 400 + text.length * 70));
    } catch (e) {
      AppLog.i('tts: device voice failed: $e');
    }
  }

  /// Phones: talk over the live app's audio (mix, duck) and keep talking in
  /// the background; wait for each line to finish before the next.
  Future<void> _mobileVoiceSetup(FlutterTts tts) async {
    try {
      await tts.awaitSpeakCompletion(true);
      if (Platform.isIOS) {
        await tts.setSharedInstance(true);
        await tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
            IosTextToSpeechAudioCategoryOptions.duckOthers,
          ],
          IosTextToSpeechAudioMode.defaultMode,
        );
      }
    } catch (e) {
      AppLog.i('tts: mobile setup: $e');
    }
  }

  Future<void> stop() async {
    _queue.clear();
    try {
      await _device?.stop();
    } catch (_) {}
  }
}
