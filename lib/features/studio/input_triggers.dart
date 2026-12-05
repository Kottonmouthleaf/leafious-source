import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../../automation/automation_engine.dart';
import '../../core/app_log.dart';

/// Global hotkeys on Windows: work even while a game or OBS has focus.
/// Polls the keyboard state (GetAsyncKeyState) for the combos actions use.
class HotkeyWatcher {
  HotkeyWatcher(this.onCombo);
  final void Function(String combo) onCombo;

  Timer? _timer;
  int Function(int)? _keyState;
  List<(String, List<int>)> _combos = [];
  final Set<String> _down = {};

  static const _mods = {'ctrl': 0x11, 'alt': 0x12, 'shift': 0x10, 'win': 0x5B};

  static int? keyCode(String k) {
    if (k.length == 1) {
      final c = k.toUpperCase().codeUnitAt(0);
      if ((c >= 0x41 && c <= 0x5A) || (c >= 0x30 && c <= 0x39)) return c;
    }
    final f = RegExp(r'^f(\d{1,2})$').firstMatch(k);
    if (f != null) {
      final n = int.parse(f[1]!);
      if (n >= 1 && n <= 24) return 0x6F + n;
    }
    final np = RegExp(r'^(num|numpad)(\d)$').firstMatch(k);
    if (np != null) return 0x60 + int.parse(np[2]!);
    return const {
      'space': 0x20, 'enter': 0x0D, 'tab': 0x09, 'esc': 0x1B, 'escape': 0x1B, 'backspace': 0x08,
      'insert': 0x2D, 'delete': 0x2E, 'home': 0x24, 'end': 0x23, 'pageup': 0x21, 'pagedown': 0x22,
      'up': 0x26, 'down': 0x28, 'left': 0x25, 'right': 0x27, 'pause': 0x13, 'scrolllock': 0x91,
      'minus': 0xBD, 'plus': 0xBB, 'comma': 0xBC, 'period': 0xBE,
    }[k];
  }

  /// Sets the combos to watch ("ctrl+shift+1" …). Starts/stops polling as needed.
  void watch(Iterable<String> combos) {
    if (!Platform.isWindows) return;
    final parsed = <(String, List<int>)>[];
    for (final raw in combos) {
      final norm = AutomationEngine.normalizeCombo(raw);
      if (norm.isEmpty) continue;
      final codes = <int>[];
      var ok = true;
      for (final part in norm.split('+')) {
        final code = _mods[part] ?? keyCode(part);
        if (code == null) {
          ok = false;
          break;
        }
        codes.add(code);
      }
      if (ok && codes.isNotEmpty) parsed.add((norm, codes));
    }
    _combos = parsed;
    if (_combos.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    try {
      _keyState ??= DynamicLibrary.open('user32.dll')
          .lookupFunction<Int16 Function(Int32), int Function(int)>('GetAsyncKeyState');
    } catch (e) {
      AppLog.i('hotkeys: unavailable ($e)');
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 50), (_) => _poll());
  }

  void _poll() {
    final ks = _keyState;
    if (ks == null) return;
    for (final (name, codes) in _combos) {
      final all = codes.every((c) => ks(c) & 0x8000 != 0);
      if (all && _down.add(name)) {
        onCombo(name);
      } else if (!all) {
        _down.remove(name);
      }
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}

typedef _MidiProcNative = Void Function(IntPtr, Uint32, IntPtr, IntPtr, IntPtr);
typedef _MidiOpenNative = Uint32 Function(Pointer<IntPtr>, Uint32, Pointer<NativeFunction<_MidiProcNative>>, IntPtr, Uint32);
typedef _MidiOpenDart = int Function(Pointer<IntPtr>, int, Pointer<NativeFunction<_MidiProcNative>>, int, int);

/// MIDI controllers / pads on Windows (winmm). Every "note on" calls [onNote].
class MidiWatcher {
  MidiWatcher(this.onNote);
  final void Function(int note, int velocity) onNote;

  final List<int> _handles = [];
  NativeCallable<_MidiProcNative>? _callback;
  int devices = 0;
  int? lastNote;

  void start() {
    if (!Platform.isWindows || _callback != null) return;
    try {
      final winmm = DynamicLibrary.open('winmm.dll');
      final numDevs = winmm.lookupFunction<Uint32 Function(), int Function()>('midiInGetNumDevs');
      final open = winmm.lookupFunction<_MidiOpenNative, _MidiOpenDart>('midiInOpen');
      final startIn = winmm.lookupFunction<Uint32 Function(IntPtr), int Function(int)>('midiInStart');
      devices = numDevs();
      if (devices == 0) return;
      _callback = NativeCallable<_MidiProcNative>.listener(_onMidi);
      for (var i = 0; i < devices; i++) {
        final h = calloc<IntPtr>();
        final r = open(h, i, _callback!.nativeFunction, 0, 0x30000 /* CALLBACK_FUNCTION */);
        if (r == 0) {
          _handles.add(h.value);
          startIn(h.value);
        }
        calloc.free(h);
      }
      AppLog.i('midi: listening on ${_handles.length} of $devices device(s)');
    } catch (e) {
      AppLog.i('midi: unavailable ($e)');
    }
  }

  void _onMidi(int handle, int msg, int instance, int p1, int p2) {
    if (msg != 0x3C3) return; // MIM_DATA
    final status = p1 & 0xF0, note = (p1 >> 8) & 0x7F, vel = (p1 >> 16) & 0x7F;
    if (status == 0x90 && vel > 0) {
      lastNote = note;
      onNote(note, vel);
    }
  }

  void dispose() {
    try {
      final winmm = DynamicLibrary.open('winmm.dll');
      final stop = winmm.lookupFunction<Uint32 Function(IntPtr), int Function(int)>('midiInStop');
      final close = winmm.lookupFunction<Uint32 Function(IntPtr), int Function(int)>('midiInClose');
      for (final h in _handles) {
        stop(h);
        close(h);
      }
    } catch (_) {}
    _handles.clear();
    _callback?.close();
    _callback = null;
  }
}
