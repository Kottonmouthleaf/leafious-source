import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/app_paths.dart';

/// "My Media": videos, GIFs and pictures people drop in a folder and use in
/// actions ("Video / GIF / picture on stream"). Served to overlays at /media/.
class MediaLibrary {
  static const _video = {'.mp4', '.webm', '.mov', '.m4v'};
  static const _image = {'.gif', '.png', '.jpg', '.jpeg', '.webp', '.apng'};

  static Future<String> folder() async {
    final sep = Platform.pathSeparator;
    final dir = Platform.isWindows
        ? '${Platform.environment['LOCALAPPDATA'] ?? (await getApplicationSupportDirectory()).path}$sep${AppPaths.folder}${sep}My Media'
        : '${(await getApplicationSupportDirectory()).path}${sep}My Media';
    Directory(dir).createSync(recursive: true);
    return dir;
  }

  static String _ext(String name) {
    final i = name.lastIndexOf('.');
    return i < 0 ? '' : name.substring(i).toLowerCase();
  }

  static bool isVideo(String name) => _video.contains(_ext(name));
  static bool isMedia(String name) => _video.contains(_ext(name)) || _image.contains(_ext(name));

  /// File names in My Media, A–Z.
  static Future<List<String>> list() async {
    try {
      final dir = Directory(await folder());
      final names = [
        for (final f in dir.listSync().whereType<File>())
          if (isMedia(f.uri.pathSegments.last)) Uri.decodeComponent(f.uri.pathSegments.last),
      ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return names;
    } catch (_) {
      return const [];
    }
  }

  static String contentType(String name) => switch (_ext(name)) {
        '.mp4' || '.m4v' => 'video/mp4',
        '.webm' => 'video/webm',
        '.mov' => 'video/quicktime',
        '.gif' => 'image/gif',
        '.png' || '.apng' => 'image/png',
        '.jpg' || '.jpeg' => 'image/jpeg',
        '.webp' => 'image/webp',
        _ => 'application/octet-stream',
      };

  /// Serves /media/<name>, with byte ranges so videos can seek and loop.
  static Future<void> serve(HttpRequest req, String name) async {
    final res = req.response;
    final safe = name.replaceAll(RegExp(r'[\\/]'), '');
    final file = File('${await folder()}${Platform.pathSeparator}$safe');
    if (safe.isEmpty || !isMedia(safe) || !await file.exists()) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
      return;
    }
    final length = await file.length();
    res.headers
      ..set('content-type', contentType(safe))
      ..set('accept-ranges', 'bytes')
      ..set('cache-control', 'no-cache');
    var start = 0, end = length - 1;
    final range = req.headers.value('range');
    final m = range == null ? null : RegExp(r'bytes=(\d*)-(\d*)').firstMatch(range);
    if (m != null) {
      if (m[1]!.isNotEmpty) start = int.parse(m[1]!);
      if (m[2]!.isNotEmpty) end = int.parse(m[2]!);
      if (m[1]!.isEmpty && m[2]!.isNotEmpty) {
        start = length - int.parse(m[2]!);
        end = length - 1;
      }
      if (start < 0 || start >= length || end >= length || start > end) {
        res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        res.headers.set('content-range', 'bytes */$length');
        await res.close();
        return;
      }
      res.statusCode = HttpStatus.partialContent;
      res.headers.set('content-range', 'bytes $start-$end/$length');
    }
    res.contentLength = end - start + 1;
    try {
      await res.addStream(file.openRead(start, end + 1));
    } catch (_) {}
    await res.close();
  }
}
