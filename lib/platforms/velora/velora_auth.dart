import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../core/app_keys.dart';
import '../../core/app_log.dart';
import '../../state/settings_store.dart';

class VeloraAccount {
  const VeloraAccount({required this.id, required this.username, required this.displayName, this.avatarUrl});
  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;
}

/// "Sign in with Velora" (OAuth 2.0 + PKCE, developer.velora.tv/docs/authentication).
/// Signing in turns on Volts / subs / follows / raids alerts (Events API) and
/// sending chat. Reading chat never needs it.
class VeloraAuth {
  static SettingsStore? store;
  static const api = 'https://api.velora.tv';
  static const authorizeBase = 'https://velora.tv/oauth/authorize';
  static const redirectUri = 'http://127.0.0.1:21213/auth/velora';
  static const scopes = 'user:read chat:read chat:write';

  static bool get configured => AppKeys.veloraClientId.isNotEmpty;
  static Map<String, dynamic>? get _saved => store?.veloraAuth;
  static bool get signedIn => _saved?['access'] != null;

  static VeloraAccount? get account {
    final s = _saved;
    if (s == null || s['username'] == null) return null;
    return VeloraAccount(
      id: '${s['userId'] ?? ''}',
      username: '${s['username']}',
      displayName: '${s['displayName'] ?? s['username']}',
      avatarUrl: s['avatar'] as String?,
    );
  }

  /// Completed by the local server when the browser lands on [redirectUri].
  static Completer<Uri>? pending;

  static String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

  /// Starts a sign-in: returns the page to open plus the PKCE verifier.
  static ({Uri url, String verifier, String state}) begin() {
    final rnd = Random.secure();
    final verifier = _b64(List<int>.generate(32, (_) => rnd.nextInt(256)));
    final state = _b64(List<int>.generate(16, (_) => rnd.nextInt(256)));
    final challenge = _b64(sha256.convert(ascii.encode(verifier)).bytes);
    pending = Completer<Uri>();
    final url = Uri.parse(authorizeBase).replace(queryParameters: {
      'client_id': AppKeys.veloraClientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': scopes,
      'state': state,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
    });
    return (url: url, verifier: verifier, state: state);
  }

  /// Called with the redirect URL (from the sign-in window or the local server).
  static void redirected(Uri uri) {
    final p = pending;
    if (p != null && !p.isCompleted) p.complete(uri);
  }

  static Future<Map<String, dynamic>> _token(Map<String, String> body) async {
    final res = await http
        .post(Uri.parse('$api/api/developer/oauth/token'),
            headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
            body: jsonEncode({
              'client_id': AppKeys.veloraClientId,
              if (AppKeys.veloraClientSecret.isNotEmpty) 'client_secret': AppKeys.veloraClientSecret,
              ...body,
            }))
        .timeout(const Duration(seconds: 20));
    final j = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body);
    if (res.statusCode >= 400 || j is! Map || j['access_token'] == null) {
      final msg = j is Map ? (j['error_description'] ?? j['message'] ?? j['error']) : null;
      throw StateError('Velora sign-in failed${msg != null ? ': $msg' : ' (${res.statusCode})'}');
    }
    return Map<String, dynamic>.from(j);
  }

  /// Exchanges the redirect's code for tokens and saves the account.
  static Future<VeloraAccount> finish(Uri redirect, String verifier, String state) async {
    final q = redirect.queryParameters;
    if (q['error'] != null) throw StateError('Velora sign-in was cancelled (${q['error_description'] ?? q['error']})');
    if (q['state'] != null && q['state'] != state) throw StateError('Velora sign-in expired, please try again');
    final code = q['code'];
    if (code == null || code.isEmpty) throw StateError('Velora did not send a sign-in code');
    final t = await _token({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': verifier,
    });
    _save(t);
    final me = await _me();
    AppLog.i('velora: signed in as ${me.username}');
    return me;
  }

  static void _save(Map<String, dynamic> t, [Map<String, dynamic>? keep]) {
    final old = keep ?? _saved ?? {};
    store?.veloraAuth = {
      ...old,
      'access': t['access_token'],
      'refresh': t['refresh_token'] ?? old['refresh'],
      'expires': DateTime.now().add(Duration(seconds: (t['expires_in'] as num?)?.toInt() ?? 3600)).toIso8601String(),
    };
  }

  static Future<VeloraAccount> _me() async {
    final tok = await accessToken();
    final res = await http.get(Uri.parse('$api/api/users/me'), headers: {
      'Authorization': 'Bearer $tok',
      'Accept': 'application/json',
    }).timeout(const Duration(seconds: 15));
    if (res.statusCode >= 400) throw StateError('Could not read your Velora profile (${res.statusCode})');
    var j = jsonDecode(res.body);
    if (j is Map && j['user'] is Map) j = j['user'];
    if (j is Map && j['data'] is Map) j = j['data'];
    final m = j is Map ? j : const {};
    final username = '${m['username'] ?? m['login'] ?? m['name'] ?? ''}';
    store?.veloraAuth = {
      ...?_saved,
      'userId': '${m['id'] ?? m['userId'] ?? ''}',
      'username': username,
      'displayName': '${m['displayName'] ?? m['display_name'] ?? username}',
      'avatar': m['avatarUrl'] ?? m['avatar'] ?? m['profilePicture'],
    };
    return account!;
  }

  /// A valid access token, refreshed when it's about to expire. Null = signed out.
  static Future<String?> accessToken({bool force = false}) async {
    final s = _saved;
    if (s == null || s['access'] == null) return null;
    final exp = DateTime.tryParse('${s['expires']}') ?? DateTime(2000);
    if (!force && exp.isAfter(DateTime.now().add(const Duration(minutes: 2)))) return '${s['access']}';
    final refresh = s['refresh'];
    if (refresh == null) return force ? null : '${s['access']}';
    try {
      _save(await _token({'grant_type': 'refresh_token', 'refresh_token': '$refresh'}), s);
      return '${_saved!['access']}';
    } catch (e) {
      AppLog.i('velora: refresh failed ($e)');
      if (exp.isBefore(DateTime.now())) signOut();
      return null;
    }
  }

  static void signOut() => store?.veloraAuth = null;
}
