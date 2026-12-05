import 'dart:io';

/// The app's data folder name (%LOCALAPPDATA%\Leafious on Windows).
class AppPaths {
  static const name = 'Leafious';
  static String folder = name;

  /// Kept as the single start-up hook for data-folder housekeeping.
  static void migrate() {
    if (!Platform.isWindows) return;
  }
}
