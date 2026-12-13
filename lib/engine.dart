import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_service/audio_service.dart' as svc;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tags.dart';
import 'theme.dart';

/// عنصر وسائط (ملف صوت أو فيديو أو رابط)
class Entry {
  final String path;
  final String title;
  final bool isVideo;
  const Entry(this.path, this.title, this.isVideo);

  Map<String, dynamic> toJson() => {'p': path, 't': title, 'v': isVideo};
  factory Entry.fromJson(Map<String, dynamic> j) =>
      Entry(j['p'] as String, j['t'] as String, j['v'] == true);
}

/// وسوم الأغنية (العنوان / الفنان / الألبوم)
class TagInfo {
  final String title;
  final String artist;
  final String album;
  const TagInfo(this.title, this.artist, this.album);
}

/// المحرك المركزي: مشغل واحد للصوت والفيديو + المعادل + القوائم + المفضلة + الأغلفة
class Hu92Engine {
  Hu92Engine._();
  static final Hu92Engine instance = Hu92Engine._();

  late final Player player;
  late final VideoController controller;
  late final SharedPreferences prefs;
  Hu92Handler? handler;

  // ───────── الحالة ─────────
  final ValueNotifier<List<Entry>> queue = ValueNotifier(<Entry>[]);
  final ValueNotifier<int> index = ValueNotifier(-1);
  final ValueNotifier<bool> shuffle = ValueNotifier(false);
  final ValueNotifier<PlaylistMode> repeat = ValueNotifier(PlaylistMode.none);
  final ValueNotifier<bool> eqEnabled = ValueNotifier(false);
  final ValueNotifier<List<double>> eqGains =
      ValueNotifier(List<double>.filled(10, 0));
  final ValueNotifier<Map<String, List<Entry>>> playlists = ValueNotifier({});

  /// كل الملفات التي وجدها المسح
  final ValueNotifier<List<Entry>> allMedia = ValueNotifier(<Entry>[]);
  final ValueNotifier<List<Entry>> favorites = ValueNotifier(<Entry>[]);
  final ValueNotifier<List<Entry>> history = ValueNotifier(<Entry>[]);
  final Map<String, int> plays = {};

  /// صور مخصصة يحددها المستخدم: مسار الملف -> مسار الصورة
  final Map<String, String> customCovers = {};
  final Map<String, TagInfo> tags = {};
  final ValueNotifier<int> tagsVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> coverVersion = ValueNotifier<int>(0);
  final ValueNotifier<bool> indexing = ValueNotifier<bool>(false);
  final ValueNotifier<DateTime?> sleepEnd = ValueNotifier<DateTime?>(null);

  Timer? _sleep;
  String? _lastTracked;

  static const List<int> eqFreqs = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
  static const Map<String, List<double>> eqPresets = {
    'عادي': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    'باس': [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
    'ثلاثي': [0, 0, 0, 0, 0, 1, 3, 4, 5, 6],
    'صوت': [-2, -1, 0, 3, 4, 4, 3, 1, 0, -1],
    'روك': [5, 3, 2, -1, -2, -1, 2, 4, 5, 6],
    'كلاسيك': [4, 3, 2, 1, -1, -1, 0, 2, 3, 4],
  };

  Entry? get current {
    final q = queue.value;
    final i = index.value;
    return (i >= 0 && i < q.length) ? q[i] : null;
  }

  List<String> get extraRoots => prefs.getStringList('roots') ?? <String>[];

  Future<void> addRoot(String path) async {
    final r = List<String>.of(extraRoots);
    if (!r.contains(path)) {
      r.add(path);
      await prefs.setStringList('roots', r);
    }
  }

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    player = Player(configuration: const PlayerConfiguration(title: 'Hu92player'));
    controller = VideoController(player);

    ThemeController.instance.load(prefs);
    _loadPlaylists();
    _loadEq();
    favorites.value = _loadEntries('fav');
    history.value = _loadEntries('hist');
    _loadPlays();
    _loadCovers();
    await _loadTags();

    try {
      // ترميز ترجمات عربية قديمة (cp1256) مع UTF-8
      await (player.platform as dynamic).setProperty('sub-codepage', 'utf8:cp1256');
    } catch (_) {}

    if (Platform.isAndroid) {
      try {
        handler = await svc.AudioService.init(
          builder: () => Hu92Handler(this),
          config: const svc.AudioServiceConfig(
            androidNotificationChannelId: 'com.hu92.player.audio',
            androidNotificationChannelName: 'Hu92player',
            androidNotificationOngoing: true,
          ),
        ).timeout(const Duration(seconds: 8));
      } catch (e) {
        debugPrint('audio_service init failed: $e');
      }
    }

    player.stream.playlist.listen((pl) {
      index.value = pl.index;
      handler?.syncItem();
      _track();
    });
    player.stream.duration.listen((_) => handler?.syncItem());

    await applyEq();
  }

  // ───────────── العرض: عنوان / فنان / ألبوم ─────────────
  String titleOf(Entry en) {
    if (en.isVideo) return en.title;
    final t = tags[en.path]?.title.trim() ?? '';
    return t.isNotEmpty ? t : en.title;
  }

  String artistOf(Entry en) => tags[en.path]?.artist.trim() ?? '';
  String albumOf(Entry en) => tags[en.path]?.album.trim() ?? '';

  // ───────────── التشغيل ─────────────
  Future<void> playList(List<Entry> list, int start) async {
    if (list.isEmpty) return;
    _lastTracked = null;
    queue.value = List<Entry>.of(list);
    await player.open(
      Playlist(list.map((e) => Media(e.path)).toList(), index: start),
    );
  }

  Future<void> enqueue(Entry en) async {
    if (queue.value.isEmpty) {
      await playList([en], 0);
      return;
    }
    queue.value = [...queue.value, en];
    await player.add(Media(en.path));
  }

  Future<void> toggleShuffle() async {
    shuffle.value = !shuffle.value;
    await player.setShuffle(shuffle.value);
  }

  Future<void> cycleRepeat() async {
    final next = {
      PlaylistMode.none: PlaylistMode.loop,
      PlaylistMode.loop: PlaylistMode.single,
      PlaylistMode.single: PlaylistMode.none,
    }[repeat.value]!;
    repeat.value = next;
    await player.setPlaylistMode(next);
  }

  void setSleep(Duration? d) {
    _sleep?.cancel();
    _sleep = null;
    sleepEnd.value = null;
    if (d != null) {
      sleepEnd.value = DateTime.now().add(d);
      _sleep = Timer(d, () {
        player.pause();
        sleepEnd.value = null;
      });
    }
  }

  // ───────────── السجل وعدد مرات التشغيل ─────────────
  void _track() {
    final c = current;
    if (c == null || _lastTracked == c.path) return;
    _lastTracked = c.path;
    plays[c.path] = (plays[c.path] ?? 0) + 1;
    final h = List<Entry>.of(history.value)..removeWhere((e) => e.path == c.path);
    h.insert(0, c);
    if (h.length > 100) h.removeRange(100, h.length);
    history.value = h;
    _saveHistory();
  }

  void _saveHistory() {
    prefs.setString('hist', jsonEncode(history.value.map((e) => e.toJson()).toList()));
    prefs.setString('plays', jsonEncode(plays));
  }

  void _loadPlays() {
    try {
      final raw = prefs.getString('plays');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      j.forEach((k, v) => plays[k] = (v as num).toInt());
    } catch (_) {}
  }

  List<Entry> mostPlayed() {
    final map = <String, Entry>{};
    for (final e in [...allMedia.value, ...history.value, ...favorites.value]) {
      map[e.path] = e;
    }
    final keys = plays.keys.where((k) => map.containsKey(k)).toList()
      ..sort((a, b) => (plays[b] ?? 0).compareTo(plays[a] ?? 0));
    return keys.take(100).map((k) => map[k]!).toList();
  }

  List<Entry> _loadEntries(String key) {
    try {
      final raw = prefs.getString(key);
      if (raw == null) return <Entry>[];
      return (jsonDecode(raw) as List)
          .map((e) => Entry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return <Entry>[];
    }
  }

  // ───────────── المفضلة ─────────────
  bool isFav(String path) => favorites.value.any((e) => e.path == path);

  Future<void> toggleFav(Entry en) async {
    final l = List<Entry>.of(favorites.value);
    final i = l.indexWhere((e) => e.path == en.path);
    if (i >= 0) {
      l.removeAt(i);
    } else {
      l.insert(0, en);
    }
    favorites.value = l;
    await prefs.setString('fav', jsonEncode(l.map((e) => e.toJson()).toList()));
  }

  // ───────────── الوسوم (فنان / ألبوم) ─────────────
  Future<File> _tagFile() async {
    final d = await getApplicationSupportDirectory();
    return File(pth.join(d.path, 'tags_v1.json'));
  }

  Future<void> _loadTags() async {
    try {
      final f = await _tagFile();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      j.forEach((k, v) {
        final l = (v as List).map((x) => x.toString()).toList();
        if (l.length >= 3) tags[k] = TagInfo(l[0], l[1], l[2]);
      });
    } catch (_) {}
  }

  Future<void> _saveTags() async {
    try {
      final f = await _tagFile();
      await f.writeAsString(jsonEncode(
          tags.map((k, v) => MapEntry(k, [v.title, v.artist, v.album]))));
    } catch (_) {}
  }

  /// يقرأ وسوم الملفات الجديدة في الخلفية (دفعات) دون تجميد الواجهة
  Future<void> indexTags(List<Entry> list) async {
    if (indexing.value) return;
    indexing.value = true;
    try {
      final todo = list
          .where((x) =>
              !x.isVideo && !x.path.startsWith('http') && !tags.containsKey(x.path))
          .map((x) => x.path)
          .toList();
      for (var i = 0; i < todo.length; i += 60) {
        final batch = todo.sublist(i, math.min(i + 60, todo.length));
        final res = await compute<List<String>, List<String>>(readTagsBatch, batch);
        for (var k = 0; k + 3 < res.length; k += 4) {
          tags[res[k]] = TagInfo(res[k + 1], res[k + 2], res[k + 3]);
        }
        tagsVersion.value++;
      }
      if (todo.isNotEmpty) await _saveTags();
    } catch (e) {
      debugPrint('indexTags failed: $e');
    } finally {
      indexing.value = false;
    }
  }

  // ───────────── صور الأغلفة ─────────────
  int _running = 0;
  final List<Completer<void>> _waiters = [];

  /// نسمح بقراءتين فقط بنفس الوقت حتى لا تتجمد الواجهة أثناء التمرير
  Future<T> _limited<T>(Future<T> Function() f) async {
    while (_running >= 2) {
      final c = Completer<void>();
      _waiters.add(c);
      await c.future;
    }
    _running++;
    try {
      return await f();
    } finally {
      _running--;
      if (_waiters.isNotEmpty) _waiters.removeAt(0).complete();
    }
  }

  final Map<String, Future<ImageProvider?>> _coverImgs = {};
  final Map<String, Uri?> _artUris = {};

  Future<Uint8List?> coverBytes(String path) {
    if (path.startsWith('http')) return Future<Uint8List?>.value(null);
    return _limited<Uint8List?>(
        () => compute<String, Uint8List?>(readCover, path));
  }

  /// الصورة المخصصة أولاً، ثم الغلاف المدمج داخل الملف، وإلا null
  Future<ImageProvider?> coverFor(Entry en) {
    if (_coverImgs.length > 60) _coverImgs.clear();
    return _coverImgs.putIfAbsent(en.path, () async {
      final cust = customCovers[en.path];
      if (cust != null && File(cust).existsSync()) {
        return FileImage(File(cust));
      }
      if (en.isVideo) return null;
      final b = await coverBytes(en.path);
      return b == null ? null : MemoryImage(b);
    });
  }

  /// رابط الصورة لإشعار الأندرويد / شاشة القفل
  Future<Uri?> coverUri(Entry en) async {
    if (_artUris.containsKey(en.path)) return _artUris[en.path];
    Uri? u;
    final cust = customCovers[en.path];
    if (cust != null && File(cust).existsSync()) {
      u = Uri.file(cust);
    } else if (!en.isVideo) {
      final b = await coverBytes(en.path);
      if (b != null) {
        final dir = await getTemporaryDirectory();
        final f = File(pth.join(dir.path, 'art_${hashOf(en.path)}.jpg'));
        if (!f.existsSync()) await f.writeAsBytes(b);
        u = Uri.file(f.path);
      }
    }
    _artUris[en.path] = u;
    return u;
  }

  void _loadCovers() {
    try {
      final raw = prefs.getString('covers');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      j.forEach((k, v) => customCovers[k] = v.toString());
    } catch (_) {}
  }

  void _coversChanged(String path) {
    _coverImgs.remove(path);
    _artUris.remove(path);
    coverVersion.value++;
    handler?.syncItem();
  }

  /// يفتح معرض الصور ويحفظ صورة مخصصة لهذا العنصر
  Future<bool> pickCover(Entry en) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image);
      final src = r?.files.single.path;
      if (src == null) return false;
      final base = await getApplicationSupportDirectory();
      final dir = Directory(pth.join(base.path, 'covers'));
      await dir.create(recursive: true);
      final name =
          '${hashOf(en.path)}_${DateTime.now().millisecondsSinceEpoch}${pth.extension(src)}';
      final dest = pth.join(dir.path, name);
      await File(src).copy(dest);
      final old = customCovers[en.path];
      if (old != null) {
        try {
          await File(old).delete();
        } catch (_) {}
      }
      customCovers[en.path] = dest;
      await prefs.setString('covers', jsonEncode(customCovers));
      _coversChanged(en.path);
      return true;
    } catch (e) {
      debugPrint('pickCover failed: $e');
      return false;
    }
  }

  Future<void> clearCover(Entry en) async {
    final old = customCovers.remove(en.path);
    if (old != null) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
    await prefs.setString('covers', jsonEncode(customCovers));
    _coversChanged(en.path);
  }

  // ───────────── المعادل الصوتي ─────────────
  void _loadEq() {
    try {
      final raw = prefs.getString('eq');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      eqEnabled.value = j['e'] == true;
      final g = (j['g'] as List).map((x) => (x as num).toDouble()).toList();
      if (g.length == 10) eqGains.value = g;
    } catch (_) {}
  }

  Future<void> setEq({List<double>? gains, bool? enabled}) async {
    if (gains != null) eqGains.value = List<double>.of(gains);
    if (enabled != null) eqEnabled.value = enabled;
    await prefs.setString(
        'eq', jsonEncode({'e': eqEnabled.value, 'g': eqGains.value}));
    await applyEq();
  }

  Future<void> applyEq() async {
    String af = '';
    final g = eqGains.value;
    if (eqEnabled.value && g.any((x) => x.abs() > 0.05)) {
      final parts = <String>[];
      for (var i = 0; i < 10; i++) {
        if (g[i].abs() > 0.05) {
          parts.add(
              'equalizer=f=${eqFreqs[i]}:width_type=o:w=1:g=${g[i].toStringAsFixed(1)}');
        }
      }
      af = 'lavfi=[${parts.join(',')}]';
    }
    try {
      await (player.platform as dynamic).setProperty('af', af);
    } catch (e) {
      debugPrint('EQ not applied: $e');
    }
  }

  // ───────────── قوائم التشغيل ─────────────
  void _loadPlaylists() {
    try {
      final raw = prefs.getString('playlists');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      playlists.value = j.map((k, v) => MapEntry(
            k,
            (v as List)
                .map((e) => Entry.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList(),
          ));
    } catch (_) {}
  }

  Future<void> _savePlaylists() => prefs.setString(
        'playlists',
        jsonEncode(playlists.value
            .map((k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()))),
      );

  Future<void> createPlaylist(String name) async {
    final m = Map<String, List<Entry>>.of(playlists.value);
    m.putIfAbsent(name, () => <Entry>[]);
    playlists.value = m;
    await _savePlaylists();
  }

  Future<void> addToPlaylist(String name, Entry en) async {
    final m = Map<String, List<Entry>>.of(playlists.value);
    final l = List<Entry>.of(m[name] ?? <Entry>[]);
    if (!l.any((x) => x.path == en.path)) l.add(en);
    m[name] = l;
    playlists.value = m;
    await _savePlaylists();
  }

  Future<void> removeFromPlaylist(String name, Entry en) async {
    final m = Map<String, List<Entry>>.of(playlists.value);
    m[name] = (m[name] ?? <Entry>[]).where((x) => x.path != en.path).toList();
    playlists.value = m;
    await _savePlaylists();
  }

  Future<void> deletePlaylist(String name) async {
    final m = Map<String, List<Entry>>.of(playlists.value)..remove(name);
    playlists.value = m;
    await _savePlaylists();
  }
}

/// ربط المشغل بإشعار التحكم وتشغيل الخلفية (أندرويد)
class Hu92Handler extends svc.BaseAudioHandler with svc.SeekHandler {
  final Hu92Engine e;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  Hu92Handler(this.e) {
    final p = e.player;
    p.stream.playing.listen((_) => _broadcast());
    p.stream.buffering.listen((_) => _broadcast());
    p.stream.rate.listen((_) => _broadcast());
    p.stream.completed.listen((_) => _broadcast());
    p.stream.position.listen((_) {
      final now = DateTime.now();
      if (now.difference(_last).inSeconds >= 5) _broadcast();
    });
  }

  void _broadcast() {
    _last = DateTime.now();
    final s = e.player.state;
    playbackState.add(svc.PlaybackState(
      controls: [
        svc.MediaControl.skipToPrevious,
        s.playing ? svc.MediaControl.pause : svc.MediaControl.play,
        svc.MediaControl.skipToNext,
        svc.MediaControl.stop,
      ],
      systemActions: const {
        svc.MediaAction.seek,
        svc.MediaAction.seekForward,
        svc.MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: s.buffering
          ? svc.AudioProcessingState.buffering
          : svc.AudioProcessingState.ready,
      playing: s.playing,
      updatePosition: s.position,
      speed: s.rate,
    ));
  }

  void syncItem() {
    final c = e.current;
    if (c == null) return;
    _publish(c);
  }

  Future<void> _publish(Entry c) async {
    Uri? art;
    try {
      art = await e.coverUri(c);
    } catch (_) {}
    if (e.current?.path != c.path) return;
    final artist = e.artistOf(c);
    final album = e.albumOf(c);
    mediaItem.add(svc.MediaItem(
      id: c.path,
      title: e.titleOf(c),
      album: album.isEmpty ? 'Hu92player' : album,
      artist: artist.isEmpty ? null : artist,
      duration: e.player.state.duration,
      artUri: art,
    ));
    _broadcast();
  }

  @override
  Future<void> play() => e.player.play();

  @override
  Future<void> pause() => e.player.pause();

  @override
  Future<void> seek(Duration position) async {
    await e.player.seek(position);
    _broadcast();
  }

  @override
  Future<void> skipToNext() => e.player.next();

  @override
  Future<void> skipToPrevious() => e.player.previous();

  @override
  Future<void> stop() async {
    await e.player.pause();
    await super.stop();
  }
}
