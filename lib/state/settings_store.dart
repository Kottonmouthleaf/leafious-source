import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../automation/rule.dart';
import '../features/community.dart';
import '../features/tts/tts_service.dart';

/// The signed-in TikTok account (from the in-app TikTok sign-in).
class TikTokAccount {
  const TikTokAccount({required this.username, required this.nickname, this.avatarUrl});
  final String username;
  final String nickname;
  final String? avatarUrl;

  Map<String, dynamic> toJson() => {'username': username, 'nickname': nickname, 'avatarUrl': avatarUrl};
  factory TikTokAccount.fromJson(Map<String, dynamic> j) => TikTokAccount(
        username: j['username'] as String? ?? '',
        nickname: j['nickname'] as String? ?? '',
        avatarUrl: j['avatarUrl'] as String?,
      );
}

/// Local persistence, all in one place so it can move to secure storage or
/// cloud sync later without touching the rest of the app.
class SettingsStore {
  SettingsStore(this._prefs);
  final SharedPreferences _prefs;

  static Future<SettingsStore> open() async => SettingsStore(await SharedPreferences.getInstance());

  T? _json<T>(String key, T Function(dynamic) parse) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      return parse(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  void _put(String key, Object? value) => _prefs.setString(key, jsonEncode(value));

  /// Velora sign-in (OAuth tokens + account), see VeloraAuth.
  Map<String, dynamic>? get veloraAuth => _json('velora.auth', (v) => Map<String, dynamic>.from(v as Map));
  set veloraAuth(Map<String, dynamic>? v) => v == null ? _prefs.remove('velora.auth') : _put('velora.auth', v);

  /// Free-form saved data for newer features (OBS, wheels, subathon …).
  dynamic readJson(String key) => _json(key, (v) => v);
  void writeJson(String key, Object? v) => v == null ? _prefs.remove(key) : _put(key, v);

  String get lastChannel => _prefs.getString('tiktok.channel') ?? '';
  set lastChannel(String v) => _prefs.setString('tiktok.channel', v);

  /// Saved channel per platform (Twitch, YouTube, Kick…). TikTok uses lastChannel.
  String channelFor(String platform) =>
      platform == 'tiktok' ? lastChannel : (_prefs.getString('channel.$platform') ?? '');
  void setChannel(String platform, String v) {
    if (platform == 'tiktok') {
      lastChannel = v;
    } else {
      _prefs.setString('channel.$platform', v);
    }
  }

  /// Platforms to reconnect automatically when Leafious starts.
  List<String> get autoConnect => _prefs.getStringList('channels.auto') ?? const [];
  set autoConnect(List<String> v) => _prefs.setStringList('channels.auto', v);

  TikTokAccount? get account => _json('tiktok.account', (j) => TikTokAccount.fromJson(j as Map<String, dynamic>));
  set account(TikTokAccount? v) {
    if (v == null) {
      _prefs.remove('tiktok.account');
    } else {
      _put('tiktok.account', v.toJson());
    }
  }

  /// 'builtin' (default) or 'euler'.
  String get transport => _prefs.getString('tiktok.transport') ?? 'builtin';
  set transport(String v) => _prefs.setString('tiktok.transport', v);

  Map<String, String> get secrets =>
      _json('secrets', (j) => (j as Map).map((k, v) => MapEntry('$k', '$v'))) ?? {};
  set secrets(Map<String, String> v) => _put('secrets', v);

  List<Rule>? get rules =>
      _json('rules.v2', (j) => [for (final r in j as List) Rule.fromJson(r as Map<String, dynamic>)]);
  set rules(List<Rule>? v) => _put('rules.v2', (v ?? const []).map((r) => r.toJson()).toList());

  List<Goal>? get goals => _json('goals', (j) => [for (final g in j as List) Goal.fromJson(g as Map<String, dynamic>)]);
  set goals(List<Goal>? v) => _put('goals', (v ?? const []).map((g) => g.toJson()).toList());

  TtsSettings get tts => _json('tts', (j) => TtsSettings.fromJson(j as Map<String, dynamic>)) ?? TtsSettings();
  set tts(TtsSettings v) => _put('tts', v.toJson());

  PointsSettings get points =>
      _json('points', (j) => PointsSettings.fromJson(j as Map<String, dynamic>)) ?? PointsSettings();
  set points(PointsSettings v) => _put('points', v.toJson());

  List<dynamic> get viewers => _json('viewers', (j) => j as List<dynamic>) ?? const [];
  set viewers(List<dynamic> v) => _put('viewers', v);

  double get soundVolume => _prefs.getDouble('sound.volume') ?? 0.8;
  set soundVolume(double v) => _prefs.setDouble('sound.volume', v);
  bool get soundEnabled => _prefs.getBool('sound.enabled') ?? true;
  set soundEnabled(bool v) => _prefs.setBool('sound.enabled', v);

  bool get overlaysEnabled => _prefs.getBool('overlay.enabled') ?? true;
  set overlaysEnabled(bool v) => _prefs.setBool('overlay.enabled', v);

  List<String> get blockedTerms => _prefs.getStringList('mod.blockedTerms') ?? const [];
  set blockedTerms(List<String> v) => _prefs.setStringList('mod.blockedTerms', v);

  bool get showJoins => _prefs.getBool('feed.showJoins') ?? false;
  set showJoins(bool v) => _prefs.setBool('feed.showJoins', v);
  bool get showLikes => _prefs.getBool('feed.showLikes') ?? false;
  set showLikes(bool v) => _prefs.setBool('feed.showLikes', v);

  String get skippedVersion => _prefs.getString('update.skipped') ?? '';
  set skippedVersion(String v) => _prefs.setString('update.skipped', v);
  bool get autoUpdateCheck => _prefs.getBool('update.auto') ?? true;
  set autoUpdateCheck(bool v) => _prefs.setBool('update.auto', v);

  bool get soundsV2 => _prefs.getBool('rules.soundsV2') ?? false;
  set soundsV2(bool v) => _prefs.setBool('rules.soundsV2', v);

  bool get onboarded => _prefs.getBool('onboarded') ?? false;
  set onboarded(bool v) => _prefs.setBool('onboarded', v);
}
