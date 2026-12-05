import 'dart:io';

/// Leafious runs as the full PC studio on Windows and in Mobile mode on
/// Android / iPhone (streaming from the phone, no OBS or overlays).
class AppMode {
  static bool get isMobile => Platform.isAndroid || Platform.isIOS;
  static bool get isDesktop => !isMobile;
}
