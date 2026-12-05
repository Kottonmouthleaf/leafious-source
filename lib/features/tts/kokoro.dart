import 'dart:async';
import 'dart:io';
import '../../core/app_paths.dart';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../../core/app_log.dart';

class KokoroVoice {
  const KokoroVoice(this.sid, this.name, this.flag, this.style);
  final int sid;
  final String name;
  final String flag;
  final String style;
  String get id => 'kokoro:$sid';
}

/// Natural voices that run on the device (Kokoro-82M via sherpa-onnx).
/// One-time download, then works offline - nothing can block it.
class Kokoro {
  static const voices = [
    KokoroVoice(1, 'Bella', '🇺🇸', 'Warm, friendly'),
    KokoroVoice(3, 'Sarah', '🇺🇸', 'Bright, upbeat'),
    KokoroVoice(4, 'Sky', '🇺🇸', 'Young, cheerful'),
    KokoroVoice(2, 'Nicole', '🇺🇸', 'Soft, calm'),
    KokoroVoice(0, 'Aria', '🇺🇸', 'Balanced'),
    KokoroVoice(5, 'Adam', '🇺🇸', 'Deep, confident'),
    KokoroVoice(6, 'Michael', '🇺🇸', 'Relaxed, clear'),
    KokoroVoice(7, 'Emma', '🇬🇧', 'British, warm'),
    KokoroVoice(8, 'Isabella', '🇬🇧', 'British, lively'),
    KokoroVoice(9, 'George', '🇬🇧', 'British, rich'),
    KokoroVoice(10, 'Lewis', '🇬🇧', 'British, easygoing'),
  ];

  static const defaultVoiceId = 'kokoro:1';
  static const downloadMb = 305;
  static const _url = 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-en-v0_19.tar.bz2';
  static const _folder = 'kokoro-en-v0_19';

  static KokoroVoice byId(String id) {
    final sid = id.startsWith('kokoro:') ? int.tryParse(id.substring(7)) : null;
    return voices.firstWhere((v) => v.sid == sid, orElse: () => voices.first);
  }

  // ------------------------------------------------------------ install
  static String? _modelDir;
  static String? get cachedDir => _modelDir;
  static bool installing = false;
  static double installProgress = 0;
  static String? installStatus;

  static Future<String> _base() async {
    final dir = Platform.isWindows
        ? '${Platform.environment['LOCALAPPDATA'] ?? (await getApplicationSupportDirectory()).path}\\${AppPaths.folder}\\voices'
        : '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}voices';
    Directory(dir).createSync(recursive: true);
    return dir;
  }

  /// Folder with model.onnx etc., or null if not installed yet.
  static Future<String?> installedDir() async {
    if (_modelDir != null) return _modelDir;
    final d = '${await _base()}${Platform.pathSeparator}$_folder';
    final model = File('$d${Platform.pathSeparator}model.onnx');
    if (model.existsSync() &&
        model.lengthSync() > 300 * 1000 * 1000 &&
        File('$d${Platform.pathSeparator}voices.bin').existsSync() &&
        Directory('$d${Platform.pathSeparator}espeak-ng-data').existsSync()) {
      return _modelDir = d;
    }
    return null;
  }

  /// Downloads + unpacks the voices. [onUpdate] is called as progress changes.
  static Future<bool> install(void Function() onUpdate) async {
    if (installing) return false;
    installing = true;
    installProgress = 0;
    installStatus = 'Downloading natural voices…';
    onUpdate();
    final base = await _base();
    final archive = File('$base${Platform.pathSeparator}kokoro.tar.bz2');
    final client = http.Client();
    try {
      AppLog.i('voices: download start');
      final res = await client.send(http.Request('GET', Uri.parse(_url)));
      if (res.statusCode != 200) throw HttpException('download failed (${res.statusCode})');
      final total = res.contentLength ?? downloadMb * 1000 * 1000;
      final sink = archive.openWrite();
      var got = 0;
      var lastTick = DateTime.now();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (DateTime.now().difference(lastTick).inMilliseconds > 250) {
          lastTick = DateTime.now();
          installProgress = (got / total).clamp(0.0, 1.0);
          onUpdate();
        }
      }
      await sink.close();
      installProgress = 1;
      installStatus = 'Unpacking voices (about a minute)…';
      onUpdate();
      AppLog.i('voices: downloaded $got bytes, extracting');

      final target = Directory('$base${Platform.pathSeparator}$_folder');
      if (target.existsSync()) target.deleteSync(recursive: true);
      var extracted = false;
      if (Platform.isWindows) {
        final r = await Process.run('tar', ['-xf', archive.path, '-C', base]);
        extracted = r.exitCode == 0;
        if (!extracted) AppLog.i('voices: tar failed ${r.stderr}');
      }
      if (!extracted) {
        final src = archive.path;
        await Isolate.run(() => extractFileToDisk(src, base));
      }
      try {
        archive.deleteSync();
      } catch (_) {}
      _modelDir = null;
      final ok = await installedDir() != null;
      installStatus = ok ? 'Natural voices ready!' : 'Voices didn\'t unpack correctly - tap Download to try again.';
      AppLog.i('voices: install ${ok ? 'ok' : 'FAILED'}');
      return ok;
    } catch (e) {
      AppLog.e('voices: install failed: $e');
      installStatus = 'Download failed - check your internet and tap Download again.';
      try {
        if (archive.existsSync()) archive.deleteSync();
      } catch (_) {}
      return false;
    } finally {
      client.close();
      installing = false;
      onUpdate();
    }
  }

  // ---------------------------------------------------------- synthesis
  static SendPort? _worker;
  static Future<SendPort>? _starting;

  static Future<SendPort> _ensureWorker(String dir) {
    if (_worker != null) return Future.value(_worker!);
    return _starting ??= () async {
      final ready = ReceivePort();
      await Isolate.spawn(_workerMain, [ready.sendPort, dir], debugName: 'leafious-voice');
      final port = await ready.first as SendPort;
      _worker = port;
      return port;
    }();
  }

  /// Speaks into a WAV file (runs off the UI thread). Throws on failure.
  static Future<void> synthesize({
    required String text,
    required String voiceId,
    required double speed,
    required String wavPath,
  }) async {
    final dir = await installedDir();
    if (dir == null) throw StateError('Natural voices not downloaded');
    final worker = await _ensureWorker(dir);
    final reply = ReceivePort();
    worker.send([text, byId(voiceId).sid, speed, wavPath, reply.sendPort]);
    final result = await reply.first.timeout(const Duration(seconds: 60));
    if (result != null) throw StateError('$result');
  }

  static void _workerMain(List<Object?> args) {
    final ready = args[0] as SendPort;
    final dir = args[1] as String;
    final inbox = ReceivePort();
    ready.send(inbox.sendPort);

    sherpa.OfflineTts? tts;
    String? loadError;
    try {
      sherpa.initBindings();
      final sep = Platform.pathSeparator;
      final kokoro = sherpa.OfflineTtsKokoroModelConfig(
        model: '$dir${sep}model.onnx',
        voices: '$dir${sep}voices.bin',
        tokens: '$dir${sep}tokens.txt',
        dataDir: '$dir${sep}espeak-ng-data',
      );
      final model = sherpa.OfflineTtsModelConfig(kokoro: kokoro, numThreads: 2, debug: false);
      tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(model: model));
    } catch (e) {
      loadError = '$e';
    }

    inbox.listen((msg) {
      final m = msg as List<Object?>;
      final reply = m[4] as SendPort;
      final engine = tts;
      if (engine == null) {
        reply.send('voice engine failed to load: $loadError');
        return;
      }
      try {
        final audio = engine.generate(text: m[0] as String, sid: m[1] as int, speed: m[2] as double);
        final ok = sherpa.writeWave(filename: m[3] as String, samples: audio.samples, sampleRate: audio.sampleRate);
        reply.send(ok ? null : 'could not write audio');
      } catch (e) {
        reply.send('$e');
      }
    });
  }
}
