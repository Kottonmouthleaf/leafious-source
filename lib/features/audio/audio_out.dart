import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/app_log.dart';

/// Plays audio files (alert sounds and natural-voice TTS).
///
/// Windows: uses Windows' own built-in audio (MCI / PlaySound) - no plugin,
/// nothing to crash. Android/iOS: a few long-lived players that are reused,
/// never created/destroyed per click.
abstract class AudioOut {
  static final AudioOut instance = Platform.isWindows ? _WindowsAudio() : _MobileAudio();

  /// Completes when playback finishes (or fails).
  Future<void> playFile(String path, {double volume = 1});

  /// Copies a bundled asset (e.g. 'sounds/chime.wav') to a real file once.
  static final Map<String, String> _assetCache = {};
  static Future<String> assetFile(String asset) async {
    final cached = _assetCache[asset];
    if (cached != null && File(cached).existsSync()) return cached;
    final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}leafious_audio');
    dir.createSync(recursive: true);
    final path = '${dir.path}${Platform.pathSeparator}${asset.split('/').last}';
    final data = await rootBundle.load('assets/$asset');
    File(path).writeAsBytesSync(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    _assetCache[asset] = path;
    return path;
  }
}

// ------------------------------------------------------------------ Windows

typedef _MciNative = Uint32 Function(Pointer<Utf16> cmd, Pointer<Utf16> ret, Uint32 retLen, IntPtr hwnd);
typedef _MciDart = int Function(Pointer<Utf16> cmd, Pointer<Utf16> ret, int retLen, int hwnd);
typedef _PlaySoundNative = Int32 Function(Pointer<Utf16> sound, IntPtr hmod, Uint32 flags);
typedef _PlaySoundDart = int Function(Pointer<Utf16> sound, int hmod, int flags);
typedef _CoInitNative = Int32 Function(Pointer<Void> reserved, Uint32 coInit);
typedef _CoInitDart = int Function(Pointer<Void> reserved, int coInit);

class _WindowsAudio implements AudioOut {
  _MciDart? _mci;
  _PlaySoundDart? _playSound;
  bool _comReady = false;
  int _counter = 0;
  Pointer<Utf16>? _lastPlaySoundName;

  void _load() {
    if (_mci != null) return;
    final winmm = DynamicLibrary.open('winmm.dll');
    _mci = winmm.lookupFunction<_MciNative, _MciDart>('mciSendStringW');
    _playSound = winmm.lookupFunction<_PlaySoundNative, _PlaySoundDart>('PlaySoundW');
    if (!_comReady) {
      try {
        DynamicLibrary.open('ole32.dll').lookupFunction<_CoInitNative, _CoInitDart>('CoInitializeEx')(nullptr, 0x2);
      } catch (_) {}
      _comReady = true;
    }
  }

  (int, String) _send(String command) {
    final cmd = command.toNativeUtf16();
    final buf = calloc<Uint16>(256);
    try {
      final code = _mci!(cmd, buf.cast<Utf16>(), 255, 0);
      return (code, buf.cast<Utf16>().toDartString());
    } finally {
      calloc.free(cmd);
      calloc.free(buf);
    }
  }

  @override
  Future<void> playFile(String path, {double volume = 1}) async {
    try {
      _load();
    } catch (e) {
      AppLog.e('audio: could not load Windows audio: $e');
      return;
    }
    final alias = 'leafious${_counter++}';
    final (openErr, _) = _send('open "$path" type mpegvideo alias $alias');
    if (openErr != 0) {
      AppLog.i('audio: MCI open failed ($openErr) - using PlaySound');
      if (path.toLowerCase().endsWith('.wav')) {
        // Keep the native string alive while Windows may still read it.
        final p = path.toNativeUtf16();
        final old = _lastPlaySoundName;
        _lastPlaySoundName = p;
        _playSound!(p, 0, 0x0001 | 0x00020000); // SND_ASYNC | SND_FILENAME
        if (old != null) calloc.free(old);
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
      return;
    }
    try {
      _send('setaudio $alias volume to ${(volume.clamp(0.0, 1.0) * 1000).round()}');
      final (playErr, _) = _send('play $alias');
      if (playErr != 0) {
        AppLog.i('audio: MCI play failed ($playErr)');
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final deadline = DateTime.now().add(const Duration(minutes: 2));
      while (DateTime.now().isBefore(deadline)) {
        final (err, mode) = _send('status $alias mode');
        if (err != 0 || mode.trim() != 'playing') break;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    } finally {
      _send('close $alias');
    }
  }
}

// ------------------------------------------------------------ Android / iOS

class _MobileAudio implements AudioOut {
  final List<AudioPlayer> _players = [];
  final List<bool> _busy = [];

  @override
  Future<void> playFile(String path, {double volume = 1}) async {
    await mobileAudioContext();
    var i = _busy.indexOf(false);
    if (i < 0) {
      if (_players.length >= 4) return; // never stack a wall of sound
      _players.add(AudioPlayer()..setReleaseMode(ReleaseMode.stop));
      _busy.add(false);
      i = _players.length - 1;
    }
    _busy[i] = true;
    final p = _players[i];
    try {
      final done = p.onPlayerComplete.first;
      await p.play(DeviceFileSource(path), volume: volume.clamp(0.0, 1.0));
      await done.timeout(const Duration(minutes: 2), onTimeout: () {});
    } catch (e) {
      AppLog.e('audio: mobile playback failed: $e');
    } finally {
      _busy[i] = false;
    }
  }
}

bool _mobileCtx = false;

/// Phones: alert sounds and voices play over the live app (mixed, ducking it
/// a little) and keep playing while Leafious is in the background.
Future<void> mobileAudioContext() async {
  if (_mobileCtx || !(Platform.isAndroid || Platform.isIOS)) return;
  _mobileCtx = true;
  try {
    await AudioPlayer.global.setAudioContext(AudioContext(
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {AVAudioSessionOptions.mixWithOthers, AVAudioSessionOptions.duckOthers},
      ),
      android: const AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: true,
        contentType: AndroidContentType.speech,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
    ));
  } catch (e) {
    AppLog.e('audio: mobile audio setup failed: $e');
  }
}
