import 'dart:io';
import 'app_paths.dart';

/// Crash-safe activity log.
///
/// Every line is flushed to disk immediately, so if Leafious is ever closed by
/// a crash, the last lines show exactly what it was doing. Users can copy a
/// report from Settings → Help & diagnostics.
class AppLog {
  static File? _file;
  static String? folder;
  static final List<String> recent = [];

  /// Last lines from the previous run (useful right after a crash).
  static List<String> previousRun = const [];
  static bool previousRunEndedCleanly = true;

  static const _cleanExit = '--- Leafious closed normally ---';

  static void init({required String version}) {
    try {
      final sep = Platform.pathSeparator;
      final base = Platform.isWindows
          ? '${Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path}${sep}${AppPaths.folder}${sep}logs'
          : '${Directory.systemTemp.path}${sep}leafious_logs';
      Directory(base).createSync(recursive: true);
      folder = base;
      final f = File('$base${sep}leafious-log.txt');
      if (f.existsSync()) {
        final lines = f.readAsLinesSync();
        previousRun = lines.length > 80 ? lines.sublist(lines.length - 80) : lines;
        previousRunEndedCleanly = previousRun.isEmpty || previousRun.last.contains(_cleanExit);
        f.renameSync('$base${sep}leafious-log-previous.txt');
      }
      _file = File('$base${sep}leafious-log.txt');
    } catch (_) {/* logging must never break the app */}
    i('Leafious $version starting on ${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
    if (!previousRunEndedCleanly) i('NOTE: previous session did not close normally (possible crash)');
  }

  static void i(String message) {
    final line = '${DateTime.now().toIso8601String().substring(11, 23)}  $message';
    recent.add(line);
    if (recent.length > 400) recent.removeAt(0);
    try {
      _file?.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    } catch (_) {}
  }

  static void e(Object error, [StackTrace? stack]) {
    final s = stack?.toString().split('\n').take(12).join('\n') ?? '';
    i('ERROR $error${s.isEmpty ? '' : '\n$s'}');
  }

  static void closedNormally() => i(_cleanExit);

  /// Text the user can paste to support.
  static String report() {
    final b = StringBuffer('Leafious diagnostics\n');
    if (!previousRunEndedCleanly) {
      b
        ..writeln('\n=== Previous session (ended unexpectedly) ===')
        ..writeln(previousRun.join('\n'));
    }
    b
      ..writeln('\n=== This session ===')
      ..writeln(recent.join('\n'));
    return b.toString();
  }
}
