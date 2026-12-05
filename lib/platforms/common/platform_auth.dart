import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../core/app_keys.dart';
import '../../core/app_log.dart';
import '../../core/live_event.dart';
import '../../state/settings_store.dart';

/// A saved sign-in for Twitch / Kick / YouTube (for sending chat and mod buttons).
class PlatformToken {
  PlatformToken({
    required this.access,
    this.refresh = '',
    required this.expires,
    this.userId = '',
    this.userName = '',
    this.channelId = '',
  });
  String access;
  String refresh;
  DateTime expires;
  String userId;
  String userName;
  String channelId;

  Map<String, dynamic> toJson() => {
        'access': access,
        'refresh': refresh,
        'expires': expires.toIso8601String(),
        'userId': userId,
        'userName': userName,
        'channelId': channelId,
      };
  factory PlatformToken.fromJson(Map<String, dynamic> j) => PlatformToken(
        access: '${j['access'] ?? ''}',
        refresh: '${j['refresh'] ?? ''}',
        expires: DateTime.tryParse('${j['expires']}') ?? DateTime(2000),
        userId: '${j['userId'] ?? ''}',
        userName: '${j['userName'] ?? ''}',
        channelId: '${j['channelId'] ?? ''}',
      );
}

/// Sign-in for Twitch (device code), Kick and YouTube (browser + PKCE), ported
/// from ChatLeaf. Needs the app keys in AppKeys / keys.json.
class PlatformAuth {
  static SettingsStore? store;
  static int port = 21213;
  static final Map<String, Completer<Uri>> _redirects = {};

  static bool configured(PlatformId p) => switch (p) {
        PlatformId.twitch => AppKeys.twitchClientId.isNotEmpty,
        PlatformId.kick => AppKeys.kickClientId.isNotEmpty && AppKeys.kickClientSecret.isNotEmpty,
        PlatformId.youtube => AppKeys.googleClientId.isNotEmpty,
        _ => false,
      };

  static PlatformToken? token(PlatformId p) {
    final j = store?.readJson('auth.${p.name}');
    return j is Map ? PlatformToken.fromJson(j.cast<String, dynamic>()) : null;
  }

  static void _save(PlatformId p, PlatformToken? t) => store?.writeJson('auth.${p.name}', t?.toJson());
  static void signOut(PlatformId p) => _save(p, null);

  static String redirectUri(PlatformId p) =>
      p == PlatformId.youtube ? 'http://127.0.0.1:$port/auth/youtube' : 'http://localhost:$port/auth/${p.name}';

  /// Called by the local server for /auth/twitch|kick|youtube.
  static bool redirected(String platform, Uri uri) {
    final c = _redirects.remove(platform);
    if (c == null || c.isCompleted) return false;
    c.complete(uri);
    return true;
  }

  static String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');
  static String _rand(int n) => _b64(List<int>.generate(n, (_) => Random.secure().nextInt(256)));

  static void openBrowser(String url) {
    if (Platform.isWindows) {
      Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
    } else if (Platform.isMacOS) {
      Process.run('open', [url]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [url]);
    }
  }

  static Future<Map<String, dynamic>> _form(String url, Map<String, String> form, {Map<String, String>? headers}) async {
    final res = await http
        .post(Uri.parse(url), headers: {'Accept': 'application/json', ...?headers}, body: form)
        .timeout(const Duration(seconds: 20));
    final j = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body);
    if (res.statusCode >= 300) {
      final msg = j is Map ? (j['message'] ?? j['error_description'] ?? j['error']) : res.body;
      throw StateError('$msg (HTTP ${res.statusCode})');
    }
    return j is Map<String, dynamic> ? j : {};
  }

  static DateTime _exp(dynamic s) => DateTime.now().add(Duration(seconds: ((s as num?)?.toInt() ?? 3600) - 60));

  /// Twitch: returns the code to show; [onDone] fires when approved (or with an error).
  static Future<({String code, String url})> beginTwitch(void Function(String? account, String? error) onDone) async {
    const scopes = 'user:read:chat user:write:chat moderator:manage:banned_users moderator:manage:chat_messages '
        'moderator:read:followers channel:manage:polls channel:manage:predictions';
    final d = await _form('https://id.twitch.tv/oauth2/device', {'client_id': AppKeys.twitchClientId, 'scopes': scopes});
    final device = '${d['device_code']}';
    final interval = max(2, (d['interval'] as num?)?.toInt() ?? 5);
    final deadline = DateTime.now().add(Duration(seconds: (d['expires_in'] as num?)?.toInt() ?? 600));
    openBrowser('${d['verification_uri']}');
    unawaited(() async {
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(Duration(seconds: interval));
        try {
          final t = await _form('https://id.twitch.tv/oauth2/token', {
            'client_id': AppKeys.twitchClientId,
            'scopes': scopes,
            'device_code': device,
            'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
          });
          final tok = PlatformToken(access: '${t['access_token']}', refresh: '${t['refresh_token'] ?? ''}', expires: _exp(t['expires_in']));
          final v = await http.get(Uri.parse('https://id.twitch.tv/oauth2/validate'),
              headers: {'Authorization': 'OAuth ${tok.access}'}).timeout(const Duration(seconds: 15));
          final vj = jsonDecode(v.body) as Map;
          tok
            ..userId = '${vj['user_id'] ?? ''}'
            ..userName = '${vj['login'] ?? ''}';
          _save(PlatformId.twitch, tok);
          AppLog.i('twitch: signed in as ${tok.userName}');
          onDone(tok.userName, null);
          return;
        } catch (e) {
          final s = '$e';
          if (s.contains('authorization_pending') || s.contains('slow_down')) continue;
          onDone(null, s.replaceFirst('Bad state: ', ''));
          return;
        }
      }
      onDone(null, 'The sign-in code expired - try again');
    }());
    return (code: '${d['user_code']}', url: '${d['verification_uri']}');
  }

  /// Kick / YouTube: opens the browser, waits for the redirect, saves the token.
  static Future<String> beginBrowser(PlatformId p) async {
    final verifier = _rand(48);
    final challenge = _b64(sha256.convert(ascii.encode(verifier)).bytes);
    final state = _rand(16);
    final redirect = redirectUri(p);
    final Uri url;
    if (p == PlatformId.kick) {
      url = Uri.parse('https://id.kick.com/oauth/authorize').replace(queryParameters: {
        'response_type': 'code',
        'client_id': AppKeys.kickClientId,
        'redirect_uri': redirect,
        'scope': 'user:read channel:read chat:write moderation:ban moderation:chat_message:manage',
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
      });
    } else {
      url = Uri.parse('https://accounts.google.com/o/oauth2/v2/auth').replace(queryParameters: {
        'response_type': 'code',
        'client_id': AppKeys.googleClientId,
        'redirect_uri': redirect,
        'scope': 'https://www.googleapis.com/auth/youtube.force-ssl',
        'access_type': 'offline',
        'prompt': 'consent',
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
      });
    }
    final wait = _redirects[p.name] = Completer<Uri>();
    openBrowser(url.toString());
    final back = await wait.future.timeout(const Duration(minutes: 5), onTimeout: () {
      _redirects.remove(p.name);
      throw StateError('Sign-in timed out - try again');
    });
    final q = back.queryParameters;
    if (q['error'] != null) throw StateError('Sign-in cancelled (${q['error']})');
    if (q['state'] != state) throw StateError('Sign-in expired - try again');
    final code = q['code'] ?? '';
    PlatformToken tok;
    if (p == PlatformId.kick) {
      final t = await _form('https://id.kick.com/oauth/token', {
        'grant_type': 'authorization_code',
        'client_id': AppKeys.kickClientId,
        'client_secret': AppKeys.kickClientSecret,
        'redirect_uri': redirect,
        'code_verifier': verifier,
        'code': code,
      });
      tok = PlatformToken(access: '${t['access_token']}', refresh: '${t['refresh_token'] ?? ''}', expires: _exp(t['expires_in']));
      try {
        final u = await http.get(Uri.parse('https://api.kick.com/public/v1/users'),
            headers: {'Authorization': 'Bearer ${tok.access}', 'Accept': 'application/json'});
        final data = (jsonDecode(u.body)['data'] as List?) ?? const [];
        if (data.isNotEmpty) {
          tok
            ..userId = '${data.first['user_id']}'
            ..userName = '${data.first['name']}';
        }
      } catch (_) {}
    } else {
      final t = await _form('https://oauth2.googleapis.com/token', {
        'grant_type': 'authorization_code',
        'client_id': AppKeys.googleClientId,
        if (AppKeys.googleClientSecret.isNotEmpty) 'client_secret': AppKeys.googleClientSecret,
        'redirect_uri': redirect,
        'code_verifier': verifier,
        'code': code,
      });
      tok = PlatformToken(access: '${t['access_token']}', refresh: '${t['refresh_token'] ?? ''}', expires: _exp(t['expires_in']));
      try {
        final c = await http.get(Uri.parse('https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true'),
            headers: {'Authorization': 'Bearer ${tok.access}'});
        final items = (jsonDecode(c.body)['items'] as List?) ?? const [];
        if (items.isNotEmpty) {
          tok
            ..channelId = '${items.first['id']}'
            ..userName = '${items.first['snippet']?['title'] ?? 'YouTube'}';
        }
      } catch (_) {}
    }
    _save(p, tok);
    AppLog.i('${p.name}: signed in as ${tok.userName}');
    return tok.userName;
  }

  /// A fresh access token (refreshed when needed), or an error to show.
  static Future<PlatformToken> fresh(PlatformId p) async {
    final tok = token(p);
    if (tok == null) throw StateError('Sign in to ${p.label} in Settings first');
    if (DateTime.now().isBefore(tok.expires) || tok.refresh.isEmpty) return tok;
    final (url, form) = switch (p) {
      PlatformId.twitch => ('https://id.twitch.tv/oauth2/token', {'client_id': AppKeys.twitchClientId}),
      PlatformId.kick => (
          'https://id.kick.com/oauth/token',
          {'client_id': AppKeys.kickClientId, 'client_secret': AppKeys.kickClientSecret}
        ),
      _ => (
          'https://oauth2.googleapis.com/token',
          {'client_id': AppKeys.googleClientId, if (AppKeys.googleClientSecret.isNotEmpty) 'client_secret': AppKeys.googleClientSecret}
        ),
    };
    try {
      final t = await _form(url, {...form, 'grant_type': 'refresh_token', 'refresh_token': tok.refresh});
      tok
        ..access = '${t['access_token']}'
        ..expires = _exp(t['expires_in']);
      if ('${t['refresh_token'] ?? ''}'.isNotEmpty) tok.refresh = '${t['refresh_token']}';
      _save(p, tok);
      return tok;
    } catch (_) {
      _save(p, null);
      throw StateError('Your ${p.label} sign-in expired - please sign in again in Settings');
    }
  }

  /// Authorised JSON call. [api] is the full URL.
  static Future<dynamic> call(PlatformId p, String method, String api, {Object? body}) async {
    final tok = await fresh(p);
    final req = http.Request(method, Uri.parse(api))
      ..headers.addAll({
        'Authorization': 'Bearer ${tok.access}',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (p == PlatformId.twitch) 'Client-Id': AppKeys.twitchClientId,
      });
    if (body != null) req.body = jsonEncode(body);
    final res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 20)));
    if (res.statusCode >= 300) {
      String msg = res.body;
      try {
        final j = jsonDecode(res.body);
        msg = '${j['message'] ?? j['error']?['message'] ?? j['error'] ?? res.body}';
      } catch (_) {}
      throw StateError('${p.label}: ${msg.length > 160 ? msg.substring(0, 160) : msg} (HTTP ${res.statusCode})');
    }
    return res.body.isEmpty ? null : jsonDecode(res.body);
  }
}
