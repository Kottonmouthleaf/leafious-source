import '../core/live_event.dart';
import '../state/settings_store.dart';

/// Mobile-mode options, saved with the rest of the settings.
class MobilePrefs {
  MobilePrefs(this._store);
  final SettingsStore _store;

  T _get<T>(String key, T fallback) {
    final v = _store.readJson('mobile.$key');
    return v is T ? v : fallback;
  }

  void _set(String key, Object? v) => _store.writeJson('mobile.$key', v);

  /// The one platform the phone connects to.
  PlatformId get platform => PlatformId.values.asNameMap()[_get<String>('platform', 'tiktok')] ?? PlatformId.tiktok;
  set platform(PlatformId v) => _set('platform', v.name);

  /// Connect by itself when Leafious opens.
  bool get autoConnect => _get('autoConnect', false);
  set autoConnect(bool v) => _set('autoConnect', v);

  /// Only talk when earbuds / headphones are connected (so viewers never hear it).
  bool get earbudsOnly => _get('earbudsOnly', false);
  set earbudsOnly(bool v) => _set('earbudsOnly', v);

  /// Voice paused from the Live tab or the lock screen.
  bool get voicePaused => _get('voicePaused', false);
  set voicePaused(bool v) => _set('voicePaused', v);

  /// Smart voice line: big gifts first, skip spam, no emoji names.
  bool get smartVoice => _get('smartVoice', true);
  set smartVoice(bool v) => _set('smartVoice', v);

  /// Buzz the phone for big gifts and goals.
  bool get vibrate => _get('vibrate', true);
  set vibrate(bool v) => _set('vibrate', v);

  /// Coins that count as a "big gift" (goes to the front, buzzes).
  int get bigGift => (_store.readJson('mobile.bigGift') as num?)?.toInt() ?? 100;
  set bigGift(int v) => _set('bigGift', v);

  /// Spoken stats every N minutes (0 = off).
  int get checkInMinutes => (_store.readJson('mobile.checkIn') as num?)?.toInt() ?? 15;
  set checkInMinutes(int v) => _set('checkIn', v);

  /// Say hi to people chatting for the first time.
  bool get welcome => _get('welcome', false);
  set welcome(bool v) => _set('welcome', v);

  /// Coach: gentle reminders (ask for follows, shares, drink water).
  bool get coach => _get('coach', false);
  set coach(bool v) => _set('coach', v);

  /// Coach only talks in earbuds.
  bool get coachEarbudsOnly => _get('coachEarbuds', true);
  set coachEarbudsOnly(bool v) => _set('coachEarbuds', v);

  /// Subathon and goal callouts out loud.
  bool get callouts => _get('callouts', true);
  set callouts(bool v) => _set('callouts', v);

  /// Battery saver: slower lock-screen updates, no chat read-outs.
  bool get batterySaver => _get('batterySaver', false);
  set batterySaver(bool v) => _set('batterySaver', v);
}
