import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Only one Leafious at a time on Windows. Two copies would fight over the
/// overlay/dock port (21213) and double every alert. If Leafious is already
/// running, its window is brought to the front and this copy quits.
class SingleInstance {
  static Future<bool> alreadyRunning() async {
    if (!Platform.isWindows) return false;
    for (var port = 21213; port < 21216; port++) {
      try {
        final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 500);
        final req = await client.getUrl(Uri.parse('http://127.0.0.1:$port/health')).timeout(const Duration(milliseconds: 800));
        final res = await req.close().timeout(const Duration(milliseconds: 800));
        final body = await res.transform(utf8.decoder).join().timeout(const Duration(milliseconds: 800));
        client.close(force: true);
        if (body.contains('"leafious"')) {
          _focusExisting();
          return true;
        }
      } catch (_) {/* nothing on this port */}
    }
    return false;
  }

  static void _focusExisting() {
    try {
      final user32 = DynamicLibrary.open('user32.dll');
      final findWindow = user32.lookupFunction<IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
          int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
      final showWindow = user32.lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>('ShowWindow');
      final setForeground = user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>('SetForegroundWindow');
      final title = 'Leafious'.toNativeUtf16();
      final hwnd = findWindow(nullptr, title);
      malloc.free(title);
      if (hwnd != 0) {
        showWindow(hwnd, 9); // SW_RESTORE
        setForeground(hwnd);
      }
    } catch (_) {}
  }
}
