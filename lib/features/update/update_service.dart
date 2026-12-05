import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../core/app_log.dart';
import '../../core/app_paths.dart';

class UpdateInfo {
  UpdateInfo({
    required this.version,
    required this.notes,
    required this.pageUrl,
    this.downloadUrl,
    this.fileName,
    this.size = 0,
  });
  final String version;
  final String notes;
  final String pageUrl;

  /// Installer for this device (setup .exe on Windows, .apk on Android).
  final String? downloadUrl;
  final String? fileName;
  final int size;
}

/// Checks the public Leafious release page for a newer version.
///
/// Releases live at github.com/[owner]/[repo]/releases. Each release is tagged
/// like "v0.2.3" and carries the Windows installer (…-setup.exe) and the
/// Android app (….apk). The release description becomes "What's new".
class UpdateService {
  static const owner = 'Kottonmouthleaf';
  static const repo = 'leafious-updates';

  static Future<UpdateInfo?> check(String currentVersion) async {
    try {
      final res = await http.get(
        Uri.parse('https://api.github.com/repos/$owner/$repo/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'Leafious/$currentVersion'},
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        AppLog.i('update: check returned ${res.statusCode}');
        return null;
      }
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final version = '${j['tag_name'] ?? ''}'.replaceFirst(RegExp(r'^[vV]'), '').trim();
      if (version.isEmpty || !isNewer(version, currentVersion)) return null;

      String? url;
      String? name;
      var size = 0;
      for (final a in (j['assets'] as List? ?? const [])) {
        final n = '${(a as Map)['name']}'.toLowerCase();
        final match = Platform.isWindows ? n.endsWith('-setup.exe') : (Platform.isAndroid && n.endsWith('.apk'));
        if (match) {
          url = '${a['browser_download_url']}';
          name = '${a['name']}';
          size = (a['size'] as num?)?.toInt() ?? 0;
          break;
        }
      }
      // Phones only update from a release that actually has the phone app
      // (Windows-only releases are skipped).
      if (!Platform.isWindows && url == null) return null;
      AppLog.i('update: $version available (you have $currentVersion)');
      return UpdateInfo(
        version: version,
        notes: '${j['body'] ?? ''}'.trim(),
        pageUrl: '${j['html_url'] ?? 'https://github.com/$owner/$repo/releases'}',
        downloadUrl: url,
        fileName: name,
        size: size,
      );
    } catch (e) {
      AppLog.i('update: check failed ($e)');
      return null;
    }
  }

  /// "0.10.0" > "0.9.3", "1.0" == "1.0.0".
  static bool isNewer(String a, String b) {
    List<int> parts(String v) => v.split(RegExp(r'[.+-]')).map((p) => int.tryParse(p) ?? 0).toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final xi = i < x.length ? x[i] : 0;
      final yi = i < y.length ? y[i] : 0;
      if (xi != yi) return xi > yi;
    }
    return false;
  }

  /// Downloads the installer, reporting progress 0..1. Returns the file path.
  static Future<String> download(UpdateInfo info, void Function(double progress) onProgress) async {
    final url = info.downloadUrl;
    if (url == null) throw StateError('No download for this device');
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', Uri.parse(url))..headers['User-Agent'] = 'Leafious');
      if (res.statusCode != 200) throw HttpException('Download failed (${res.statusCode})');
      final total = res.contentLength ?? info.size;
      final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}LeafiousUpdate')..createSync(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}${info.fileName ?? 'Leafious-update-setup.exe'}');
      if (file.existsSync()) file.deleteSync();
      final sink = file.openWrite();
      var got = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress(got / total);
      }
      await sink.close();
      if (total > 0 && got != total) {
        throw const HttpException('The download was cut off. Please try again.');
      }
      AppLog.i('update: downloaded ${file.path} ($got bytes)');
      return file.path;
    } finally {
      client.close();
    }
  }

  /// Copies the saved settings to %LOCALAPPDATA%\Leafious\Backups before an
  /// update. Settings live outside the install folder and are never removed by
  /// the uninstaller; this is an extra safety copy.
  static Future<String?> backupSettings(String fromVersion) async {
    try {
      final support = await getApplicationSupportDirectory();
      final prefs = File('${support.path}${Platform.pathSeparator}shared_preferences.json');
      if (!prefs.existsSync()) return null;
      final base = Platform.isWindows
          ? '${Platform.environment['LOCALAPPDATA'] ?? support.path}\\${AppPaths.folder}\\Backups'
          : '${support.path}/Backups';
      final dir = Directory(base)..createSync(recursive: true);
      final out = '${dir.path}${Platform.pathSeparator}settings-before-update-from-$fromVersion.json';
      prefs.copySync(out);
      AppLog.i('update: settings backed up to $out');
      return out;
    } catch (e) {
      AppLog.i('update: settings backup skipped ($e)');
      return null;
    }
  }

  /// Windows: runs the new installer. It closes Leafious, removes the old
  /// version (settings kept), installs the new one and reopens Leafious.
  static Future<void> installWindows(String path, {required String fromVersion}) async {
    await backupSettings(fromVersion);
    AppLog.i('update: starting installer');
    await Process.start(path, ['/SILENT', '/SP-', '/SUPPRESSMSGBOXES', '/CLOSEAPPLICATIONS', '/NORESTART'],
        mode: ProcessStartMode.detached);
    AppLog.closedNormally();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    exit(0);
  }
}
