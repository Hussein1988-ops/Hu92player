import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart' as amr;

/// تُشغَّل داخل Isolate (عبر compute) حتى لا تُجمّد الواجهة.
/// تُرجع قائمة مسطحة: [path, title, artist, album, path, title, ...]
Future<List<String>> readTagsBatch(List<String> paths) async {
  final out = <String>[];
  for (final path in paths) {
    var t = '';
    var a = '';
    var al = '';
    try {
      final m = await amr.readMetadata(File(path), getImage: false);
      t = m.title ?? '';
      a = m.artist ?? '';
      al = m.album ?? '';
    } catch (_) {}
    out
      ..add(path)
      ..add(t)
      ..add(a)
      ..add(al);
  }
  return out;
}

/// قراءة صورة الغلاف المدمجة داخل ملف الصوت (إن وجدت)
Future<Uint8List?> readCover(String path) async {
  try {
    final m = await amr.readMetadata(File(path), getImage: true);
    if (m.pictures.isNotEmpty) {
      return m.pictures.first.bytes;
    }
  } catch (_) {}
  return null;
}
