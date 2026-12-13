import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart' as svc;
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// المحرك المركزي: مشغل واحد للصوت والفيديو + المعادل + قوائم التشغيل
class Hu92Engine {
  Hu92Engine._();
  static final Hu92Engine instance = Hu92Engine._();

  late final Player player;
  late final VideoController controller;
  late final SharedPreferences prefs;
  Hu92Handler? handler;

  final ValueNotifier<List<Entry>> queue = ValueNotifier(<Entry>[]);
  final ValueNotifier<int> index = ValueNotifier(-1);
  final ValueNotifier<bool> shuffle = ValueNotifier(false);
  final ValueNotifier<PlaylistMode> repeat = ValueNotifier(PlaylistMode.none);
  final ValueNotifier<bool> eqEnabled = ValueNotifier(false);
  final ValueNotifier<List<double>> eqGains =
      ValueNotifier(List<double>.filled(10, 0));
  final ValueNotifier<Map<String, List<Entry>>> playlists = ValueNotifier({});

  Timer? _sleep;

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
    final r = extraRoots;
    if (!r.contains(path)) {
      r.add(path);
      await prefs.setStringList('roots', r);
    }
  }

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    player = Player(configuration: const PlayerConfiguration(title: 'Hu92player'));
    controller = VideoController(player);

    _loadPlaylists();
    _loadEq();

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
        );
      } catch (e) {
        debugPrint('audio_service init failed: $e');
      }
    }

    player.stream.playlist.listen((pl) {
      index.value = pl.index;
      handler?.syncItem();
    });
    player.stream.duration.listen((_) => handler?.syncItem());

    await applyEq();
  }

  // ───────────── التشغيل ─────────────
  Future<void> playList(List<Entry> list, int start) async {
    if (list.isEmpty) return;
    queue.value = List<Entry>.of(list);
    await player.open(
      Playlist(list.map((e) => Media(e.path)).toList(), index: start),
    );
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
    if (d != null) {
      _sleep = Timer(d, () => player.pause());
    }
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
    mediaItem.add(svc.MediaItem(
      id: c.path,
      title: c.title,
      album: 'Hu92player',
      duration: e.player.state.duration,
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
