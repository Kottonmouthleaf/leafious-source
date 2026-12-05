// ignore_for_file: experimental_member_use
import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../core/app_log.dart';
import '../features/audio/audio_out.dart';

/// Lock-screen button ids.
class LockButton {
  static const voice = 'voice';
  static const skip = 'skip';
  static const end = 'end';
}

@pragma('vm:entry-point')
void leafiousServiceCallback() {
  FlutterForegroundTask.setTaskHandler(_LiveTaskHandler());
}

/// Runs inside Android's background service; only forwards lock-screen taps.
class _LiveTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp) async {}

  @override
  void onNotificationButtonPressed(String id) => FlutterForegroundTask.sendDataToMain(id);

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();
}

/// Keeps Leafious alive and talking while the creator is inside the TikTok /
/// Twitch / YouTube app:
///  * Android: a foreground service whose notification is the lock-screen
///    live card (viewers, coins, subathon, goal) with Pause / Skip / End.
///  * iPhone: a silent audio loop so iOS lets voices and sounds keep playing.
/// Also watches for earbuds / headphones.
class MobileSession {
  MobileSession({required this.onButton, required this.onHeadphones});

  final void Function(String id) onButton;
  final void Function(bool connected) onHeadphones;

  bool _initDone = false;
  bool running = false;
  bool headphones = false;
  AudioPlayer? _silence;
  StreamSubscription<AudioDevicesChangedEvent>? _devSub;
  Timer? _devPoll;

  /// Call once from main() before runApp (Android only needs it).
  static void prepare() {
    if (Platform.isAndroid) FlutterForegroundTask.initCommunicationPort();
  }

  Future<void> init() async {
    if (_initDone) return;
    _initDone = true;
    if (Platform.isAndroid) {
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'leafious_live',
          channelName: 'Leafious live card',
          channelDescription: 'Shows your live stats while Leafious runs in the background.',
          channelImportance: NotificationChannelImportance.LOW,
          priority: NotificationPriority.LOW,
          onlyAlertOnce: true,
          visibility: NotificationVisibility.VISIBILITY_PUBLIC,
        ),
        iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.nothing(),
          autoRunOnBoot: false,
          allowWakeLock: true,
          allowWifiLock: true,
        ),
      );
      FlutterForegroundTask.addTaskDataCallback(_fromService);
    }
    await _watchHeadphones();
  }

  void _fromService(Object data) {
    if (data is String) onButton(data);
  }

  static List<NotificationButton> _buttons(bool voicePaused) => [
        NotificationButton(id: LockButton.voice, text: voicePaused ? 'Voice on' : 'Pause voice'),
        const NotificationButton(id: LockButton.skip, text: 'Skip'),
        const NotificationButton(id: LockButton.end, text: 'End'),
      ];

  /// Starts background mode (when the creator goes live).
  Future<void> start({required String title, required String text, bool voicePaused = false}) async {
    await init();
    if (running) return;
    running = true;
    AppLog.i('mobile: background mode on');
    if (Platform.isAndroid) {
      try {
        if (await FlutterForegroundTask.checkNotificationPermission() != NotificationPermission.granted) {
          await FlutterForegroundTask.requestNotificationPermission();
        }
        if (await FlutterForegroundTask.isRunningService) {
          await FlutterForegroundTask.updateService(notificationTitle: title, notificationText: text);
        } else {
          await FlutterForegroundTask.startService(
            serviceId: 4141,
            notificationTitle: title,
            notificationText: text,
            notificationButtons: _buttons(voicePaused),
            callback: leafiousServiceCallback,
          );
        }
      } catch (e) {
        AppLog.e('mobile: background service failed: $e');
      }
    }
    if (Platform.isIOS) await _startSilence();
  }

  /// Refreshes the lock-screen card.
  Future<void> update({required String title, required String text, bool voicePaused = false}) async {
    if (!running || !Platform.isAndroid) return;
    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: title,
        notificationText: text,
        notificationButtons: _buttons(voicePaused),
      );
    } catch (e) {
      AppLog.i('mobile: card update failed: $e');
    }
  }

  Future<void> stop() async {
    if (!running) return;
    running = false;
    AppLog.i('mobile: background mode off');
    if (Platform.isAndroid) {
      try {
        await FlutterForegroundTask.stopService();
      } catch (_) {}
    }
    try {
      await _silence?.stop();
    } catch (_) {}
  }

  Future<void> _startSilence() async {
    try {
      await mobileAudioContext();
      final p = _silence ??= AudioPlayer();
      await p.setReleaseMode(ReleaseMode.loop);
      await p.play(DeviceFileSource(await AudioOut.assetFile('mobile/silence.wav')), volume: 0.01);
    } catch (e) {
      AppLog.e('mobile: background audio failed: $e');
    }
  }

  // ------------------------------------------------------------ earbuds
  Future<void> _watchHeadphones() async {
    try {
      final session = await AudioSession.instance;
      Future<void> check() async {
        final devices = await session.getDevices(includeInputs: false);
        final on = devices.any((d) => _isHeadphones(d.type));
        if (on != headphones) {
          headphones = on;
          AppLog.i('mobile: earbuds ${on ? 'connected' : 'disconnected'}');
          onHeadphones(on);
        }
      }

      await check();
      _devSub = session.devicesChangedEventStream.listen((_) => unawaited(check()));
      _devPoll = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(check()));
    } catch (e) {
      AppLog.i('mobile: earbud check unavailable: $e');
    }
  }

  // ignore: experimental_member_use
  static bool _isHeadphones(AudioDeviceType t) => switch (t) {
        AudioDeviceType.wiredHeadset ||
        AudioDeviceType.wiredHeadphones ||
        AudioDeviceType.bluetoothA2dp ||
        AudioDeviceType.bluetoothSco ||
        AudioDeviceType.bluetoothLe ||
        AudioDeviceType.usbAudio ||
        AudioDeviceType.hearingAid =>
          true,
        _ => false,
      };

  void dispose() {
    _devSub?.cancel();
    _devPoll?.cancel();
    unawaited(stop());
  }
}
