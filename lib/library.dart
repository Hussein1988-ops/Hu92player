import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

import 'engine.dart';

/// مسح الأجهزة بحثاً عن ملفات الصوت والفيديو
class Scanner {
  static const _audio = {
    'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'opus', 'wma', 'amr', 'mka'
  };
  static const _video = {
    'mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', '3gp', 'ts', 'm4v', 'webm',
    'mpg', 'mpeg'
  };

  static Future<void> ensurePermissions() async {
    if (!Platform.isAndroid) return;
    await [
      Permission.audio,
      Permission.videos,
      Permission.storage,
      Permission.notification,
    ].request();
  }

  static List<String> defaultRoots() {
    if (Platform.isAndroid) {
      const b = '/storage/emulated/0';
      return [
        '$b/Music',
        '$b/Download',
        '$b/Movies',
        '$b/DCIM',
        '$b/Documents',
        '$b/Recordings',
      ];
    }
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '';
    if (home.isEmpty) return [];
    return [p.join(home, 'Music'), p.join(home, 'Videos'), p.join(home, 'Downloads')];
  }

  static Future<List<Entry>> scan(List<String> extra) async {
    final out = <Entry>[];
    final seen = <String>{};
    for (final r in [...defaultRoots(), ...extra]) {
      try {
        final d = Directory(r);
        if (!await d.exists()) continue;
        await for (final f
            in d.list(recursive: true, followLinks: false).handleError((_) {})) {
          if (f is! File) continue;
          final ext = p.extension(f.path).replaceFirst('.', '').toLowerCase();
          final isV = _video.contains(ext);
          if (!isV && !_audio.contains(ext)) continue;
          if (!seen.add(f.path)) continue;
          out.add(Entry(f.path, p.basenameWithoutExtension(f.path), isV));
          if (out.length > 30000) break;
        }
      } catch (_) {}
    }
    out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return out;
  }
}
