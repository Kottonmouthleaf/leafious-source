import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../core/app_log.dart';
import 'sound/sound_service.dart';
import 'studio/media_library.dart';

/// One place for "Upload your own …" buttons. Files are copied into the
/// existing My Sounds / My Media folders, so every sound picker, alert,
/// overlay and action can use them straight away.
class Uploads {
  static const soundTypes = ['wav', 'mp3'];
  static const mediaTypes = ['gif', 'png', 'jpg', 'jpeg', 'webp', 'apng', 'mp4', 'webm', 'mov', 'm4v'];
  static const imageTypes = ['gif', 'png', 'jpg', 'jpeg', 'webp', 'apng'];

  /// Lets the streamer pick sound files; returns the new sound ids
  /// (e.g. "custom:boom.mp3"), or an empty list if they cancelled.
  static Future<List<String>> sounds() async {
    final dir = await SoundService.customFolder();
    final names = await _pickInto(dir, soundTypes, 'Choose sounds');
    await SoundService.scanCustom();
    return [for (final n in names) 'custom:$n'];
  }

  /// Videos, GIFs and pictures → My Media. Returns the file names.
  static Future<List<String>> media({bool imagesOnly = false}) async =>
      _pickInto(await MediaLibrary.folder(), imagesOnly ? imageTypes : mediaTypes, 'Choose a video, GIF or picture');

  static Future<List<String>> _pickInto(String dir, List<String> types, String title) async {
    try {
      final res = await FilePicker.platform.pickFiles(
        dialogTitle: title,
        type: FileType.custom,
        allowedExtensions: types,
        allowMultiple: true,
      );
      if (res == null) return const [];
      final out = <String>[];
      for (final f in res.files) {
        final path = f.path;
        if (path == null) continue;
        final name = _safeName(f.name);
        var dest = '$dir${Platform.pathSeparator}$name';
        // Never overwrite a different file with the same name.
        if (File(dest).existsSync() && File(dest).lengthSync() != File(path).lengthSync()) {
          final dot = name.lastIndexOf('.');
          final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
          dest = '$dir${Platform.pathSeparator}${dot < 0 ? name : name.substring(0, dot)}-$stamp${dot < 0 ? '' : name.substring(dot)}';
        }
        if (File(dest).absolute.path != File(path).absolute.path) await File(path).copy(dest);
        out.add(dest.split(Platform.pathSeparator).last);
      }
      AppLog.i('uploads: added ${out.join(', ')}');
      return out;
    } catch (e) {
      AppLog.i('uploads: failed ($e)');
      return const [];
    }
  }

  static String _safeName(String n) => n.replaceAll(RegExp(r'[\\/:*?"<>|#%]'), '_');
}
