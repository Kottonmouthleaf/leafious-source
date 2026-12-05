import 'dart:ffi';
import 'dart:io';

/// "Press keys" step: presses a key combo on Windows, like Streamer.bot's
/// keypress sub-action. Works with games and apps that listen for hotkeys.
class KeySender {
  static void Function(int, int, int, int)? _keybd;

  static const _named = <String, int>{
    'ctrl': 0x11, 'control': 0x11, 'alt': 0x12, 'shift': 0x10, 'win': 0x5B,
    'enter': 0x0D, 'return': 0x0D, 'space': 0x20, 'tab': 0x09, 'esc': 0x1B, 'escape': 0x1B,
    'backspace': 0x08, 'delete': 0x2E, 'del': 0x2E, 'insert': 0x2D, 'home': 0x24, 'end': 0x23,
    'pageup': 0x21, 'pagedown': 0x22, 'up': 0x26, 'down': 0x28, 'left': 0x25, 'right': 0x27,
    'printscreen': 0x2C, 'pause': 0x13, 'capslock': 0x14,
    'volumeup': 0xAF, 'volumedown': 0xAE, 'mute': 0xAD, 'playpause': 0xB3, 'nexttrack': 0xB0, 'prevtrack': 0xB1,
    'num0': 0x60, 'num1': 0x61, 'num2': 0x62, 'num3': 0x63, 'num4': 0x64,
    'num5': 0x65, 'num6': 0x66, 'num7': 0x67, 'num8': 0x68, 'num9': 0x69,
  };
  static const _mods = {0x11, 0x12, 0x10, 0x5B};

  static int? _code(String key) {
    final k = key.trim().toLowerCase();
    if (_named.containsKey(k)) return _named[k];
    final f = RegExp(r'^f(\d{1,2})$').firstMatch(k);
    if (f != null) {
      final n = int.parse(f[1]!);
      if (n >= 1 && n <= 24) return 0x6F + n;
    }
    if (k.length == 1) {
      final c = k.toUpperCase().codeUnitAt(0);
      if ((c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A)) return c;
    }
    return null;
  }

  /// Presses e.g. "ctrl+shift+f1", "space" or "alt+tab". Several combos can be
  /// separated with commas ("ctrl+c, ctrl+v"). Returns null or a problem.
  static Future<String?> press(String combos) async {
    if (!Platform.isWindows) return 'Pressing keys works on Windows only';
    final send = _keybd ??= DynamicLibrary.open('user32.dll')
        .lookupFunction<Void Function(Uint8, Uint8, Uint32, IntPtr), void Function(int, int, int, int)>('keybd_event');
    for (final combo in combos.split(',')) {
      if (combo.trim().isEmpty) continue;
      final codes = <int>[];
      for (final part in combo.split('+')) {
        final c = _code(part);
        if (c == null) return 'Unknown key "${part.trim()}"';
        codes.add(c);
      }
      codes.sort((a, b) => (_mods.contains(b) ? 1 : 0) - (_mods.contains(a) ? 1 : 0)); // modifiers first
      for (final c in codes) {
        send(c, 0, 0, 0);
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
      for (final c in codes.reversed) {
        send(c, 0, 2, 0); // KEYEVENTF_KEYUP
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    return null;
  }
}
