import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'engine.dart';
import 'home_page.dart';
import 'library.dart';
import 'theme.dart';
import 'widgets.dart';

final _e = Hu92Engine.instance;

String fmt(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

void openNowPlaying(BuildContext context) {
  Navigator.push(
    context,
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, __, ___) => const NowPlayingPage(),
      transitionsBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
            .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

// ───────────────────────── الشريط المصغر ─────────────────────────

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final ac = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: Listenable.merge([_e.index, _e.queue, _e.tagsVersion]),
      builder: (context, _) {
        final c = _e.current;
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: Alignment.bottomCenter,
          child: c == null
              ? const SizedBox(width: double.infinity)
              : _body(context, c, ac),
        );
      },
    );
  }

  Widget _body(BuildContext context, Entry c, Color ac) {
    final artist = _e.artistOf(c);
    return Material(
      color: kCard,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          StreamBuilder<Duration>(
            stream: _e.player.stream.position,
            initialData: _e.player.state.position,
            builder: (_, p) => StreamBuilder<Duration>(
              stream: _e.player.stream.duration,
              initialData: _e.player.state.duration,
              builder: (_, d) {
                final dur = (d.data ?? Duration.zero).inMilliseconds;
                final pos = (p.data ?? Duration.zero).inMilliseconds;
                final v = dur <= 0 ? 0.0 : (pos / dur).clamp(0.0, 1.0).toDouble();
                return LinearProgressIndicator(
                  value: v,
                  minHeight: 2,
                  backgroundColor: Colors.white12,
                );
              },
            ),
          ),
          InkWell(
            onTap: () {
              if (c.isVideo) {
                openVideo(context);
              } else {
                openNowPlaying(context);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  CoverArt(entry: c, size: 44, radius: 12),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MarqueeText(_e.titleOf(c),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600)),
                        if (artist.isNotEmpty)
                          Text(artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: ac)),
                      ],
                    ),
                  ),
                  StreamBuilder<bool>(
                    stream: _e.player.stream.playing,
                    initialData: _e.player.state.playing,
                    builder: (_, s) {
                      final pl = s.data ?? false;
                      return IconButton(
                        onPressed: () => _e.player.playOrPause(),
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (w, a) =>
                              ScaleTransition(scale: a, child: w),
                          child: Icon(
                            pl ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            key: ValueKey(pl),
                            size: 30,
                          ),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () => _e.player.next(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── شاشة التشغيل الكاملة ─────────────────────────

class _NowBackground extends StatelessWidget {
  const _NowBackground();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.index, _e.queue, _e.coverVersion]),
      builder: (_, __) {
        final c = _e.current;
        final g = gradFor(c?.title ?? 'hu92');
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 600),
          child: FutureBuilder<ImageProvider?>(
            key: ValueKey('${c?.path}_${_e.coverVersion.value}'),
            future: c == null
                ? Future<ImageProvider?>.value(null)
                : _e.coverFor(c),
            builder: (_, snap) {
              final img = snap.data;
              return Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [g[1], kBg],
                      ),
                    ),
                  ),
                  if (img != null)
                    Opacity(
                      opacity: 0.4,
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                        child: Image(
                          image: ResizeImage.resizeIfNeeded(300, null, img),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x33000000), Color(0xCC0A0E17)],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({super.key});

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rot =
      AnimationController(vsync: this, duration: const Duration(seconds: 20));
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _sync(_e.player.state.playing);
    _sub = _e.player.stream.playing.listen(_sync);
  }

  void _sync(bool playing) {
    if (!mounted) return;
    if (playing) {
      if (!_rot.isAnimating) _rot.repeat();
    } else {
      _rot.stop();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _rot.dispose();
    super.dispose();
  }

  Future<void> _pick(Entry c) async {
    final ok = await _e.pickCover(c);
    if (ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('🖼️ تم تعيين الصورة')));
    }
  }

  Widget _disc(double d, Color ac) {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.index, _e.queue]),
      builder: (_, __) {
        final c = _e.current;
        return GestureDetector(
          onLongPress: c == null ? null : () => _pick(c),
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: ac.withAlpha(90), blurRadius: 40, spreadRadius: 2),
              ],
            ),
            child: RotationTransition(
              turns: _rot,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CoverArt(entry: c, size: d, radius: d / 2),
                  Container(
                    width: d,
                    height: d,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white12, width: 6),
                    ),
                  ),
                  Container(
                    width: d * 0.16,
                    height: d * 0.16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: kBg,
                      border: Border.all(color: Colors.white24, width: 2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _titleBlock(Color ac) {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.index, _e.queue, _e.tagsVersion]),
      builder: (_, __) {
        final c = _e.current;
        final artist = c == null ? '' : _e.artistOf(c);
        final sub = artist.isNotEmpty ? artist : (c == null ? '' : folderNameOf(c));
        return Column(
          children: [
            SizedBox(
              height: 38,
              child: MarqueeText(
                c == null ? '' : _e.titleOf(c),
                center: true,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 2),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: ac)),
          ],
        );
      },
    );
  }

  Widget _seek() {
    final pl = _e.player;
    return StreamBuilder<Duration>(
      stream: pl.stream.duration,
      initialData: pl.state.duration,
      builder: (_, d) {
        final dur = d.data ?? Duration.zero;
        final maxMs = dur.inMilliseconds <= 0 ? 1 : dur.inMilliseconds;
        return StreamBuilder<Duration>(
          stream: pl.stream.position,
          initialData: pl.state.position,
          builder: (_, s) {
            final pos = s.data ?? Duration.zero;
            return Column(
              children: [
                Slider(
                  value: pos.inMilliseconds.clamp(0, maxMs).toDouble(),
                  max: maxMs.toDouble(),
                  onChanged: (v) => pl.seek(Duration(milliseconds: v.toInt())),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [Text(fmt(pos)), Text(fmt(dur))],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _mainControls(Color ac) {
    final pl = _e.player;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
            iconSize: 36,
            icon: const Icon(Icons.skip_previous_rounded),
            onPressed: () => pl.previous()),
        IconButton(
          iconSize: 30,
          icon: const Icon(Icons.replay_10_rounded),
          onPressed: () => pl.seek(pl.state.position - const Duration(seconds: 10)),
        ),
        StreamBuilder<bool>(
          stream: pl.stream.playing,
          initialData: pl.state.playing,
          builder: (_, s) {
            final playing = s.data ?? false;
            return IconButton.filled(
              iconSize: 44,
              style: IconButton.styleFrom(
                  backgroundColor: ac, foregroundColor: Colors.black),
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                child: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey(playing),
                ),
              ),
              onPressed: () => pl.playOrPause(),
            );
          },
        ),
        IconButton(
          iconSize: 30,
          icon: const Icon(Icons.forward_10_rounded),
          onPressed: () => pl.seek(pl.state.position + const Duration(seconds: 10)),
        ),
        IconButton(
            iconSize: 36,
            icon: const Icon(Icons.skip_next_rounded),
            onPressed: () => pl.next()),
      ],
    );
  }

  Widget _secondary(Color ac) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: _e.shuffle,
          builder: (_, v, __) => IconButton(
            icon: Icon(Icons.shuffle_rounded, color: v ? ac : Colors.white54),
            onPressed: _e.toggleShuffle,
          ),
        ),
        ValueListenableBuilder<PlaylistMode>(
          valueListenable: _e.repeat,
          builder: (_, v, __) => IconButton(
            icon: Icon(
              v == PlaylistMode.single
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              color: v == PlaylistMode.none ? Colors.white54 : ac,
            ),
            onPressed: _e.cycleRepeat,
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([_e.index, _e.queue]),
          builder: (_, __) {
            final c = _e.current;
            if (c == null) return const SizedBox(width: 48);
            return FavButton(entry: c);
          },
        ),
        IconButton(
          icon: const Icon(Icons.speed_rounded),
          onPressed: () => showSpeedSheet(context),
        ),
        IconButton(
          icon: const Icon(Icons.bedtime_outlined),
          onPressed: () => showSleepSheet(context),
        ),
        IconButton(
          icon: const Icon(Icons.queue_music_rounded),
          onPressed: () => showQueue(context),
        ),
      ],
    );
  }

  Widget _sleepLabel() {
    return ValueListenableBuilder<DateTime?>(
      valueListenable: _e.sleepEnd,
      builder: (_, t, __) {
        if (t == null) return const SizedBox(height: 8);
        String two(int n) => n.toString().padLeft(2, '0');
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('🌙 يتوقف التشغيل الساعة ${two(t.hour)}:${two(t.minute)}',
              style: const TextStyle(fontSize: 12, color: Colors.white60)),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ac = Theme.of(context).colorScheme.primary;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('قيد التشغيل 🎶'),
        actions: [
          IconButton(
            tooltip: 'تغيير الصورة',
            icon: const Icon(Icons.image_outlined),
            onPressed: () {
              final c = _e.current;
              if (c != null) _pick(c);
            },
          ),
          IconButton(
            tooltip: 'المعادل',
            icon: const Icon(Icons.equalizer_rounded),
            onPressed: () => showEqualizer(context),
          ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: _NowBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(top: kToolbarHeight),
              child: LayoutBuilder(
                builder: (context, cons) {
                  final d = math
                      .min(cons.maxWidth * 0.72, cons.maxHeight * 0.36)
                      .clamp(150.0, 340.0)
                      .toDouble();
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: cons.maxHeight),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _disc(d, ac),
                            const SizedBox(height: 16),
                            _titleBlock(ac),
                            _sleepLabel(),
                            _seek(),
                            _mainControls(ac),
                            const SizedBox(height: 8),
                            _secondary(ac),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── النوافذ السفلية ─────────────────────────

void showQueue(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.92,
      builder: (_, sc) => ListenableBuilder(
        listenable: Listenable.merge([_e.queue, _e.index, _e.tagsVersion]),
        builder: (_, __) {
          final q = _e.queue.value;
          final cur = _e.index.value;
          final ac = Theme.of(ctx).colorScheme.primary;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text('📃 قائمة الانتظار (${q.length})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: ListView.builder(
                  controller: sc,
                  itemCount: q.length,
                  itemBuilder: (_, i) {
                    final en = q[i];
                    final playing = i == cur;
                    return InkWell(
                      onTap: () => _e.player.jump(i),
                      child: Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        child: Row(
                          children: [
                            CoverArt(entry: en, size: 44, radius: 12),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _e.titleOf(en),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: playing ? ac : Colors.white,
                                  fontWeight:
                                      playing ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ),
                            if (playing) EqBars(color: ac),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

void showSpeedSheet(BuildContext context) {
  const rates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0];
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('⚡ سرعة التشغيل',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final r in rates)
                  ChoiceChip(
                    label: Text('${r}x'),
                    selected: _e.player.state.rate == r,
                    onSelected: (_) {
                      _e.player.setRate(r);
                      Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

void showSleepSheet(BuildContext context) {
  final opts = <String, Duration?>{
    '⏱️ 15 دقيقة': const Duration(minutes: 15),
    '⏱️ 30 دقيقة': const Duration(minutes: 30),
    '⏱️ 45 دقيقة': const Duration(minutes: 45),
    '🕐 ساعة': const Duration(hours: 1),
    '🕑 ساعتان': const Duration(hours: 2),
    '❌ إلغاء المؤقت': null,
  };
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text('🌙 مؤقت النوم',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          for (final o in opts.entries)
            ListTile(
              title: Text(o.key),
              onTap: () {
                _e.setSleep(o.value);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    ),
  );
}

void showEqualizer(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    isScrollControlled: true,
    builder: (_) => const _EqSheet(),
  );
}

class _EqSheet extends StatelessWidget {
  const _EqSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ListenableBuilder(
          listenable: Listenable.merge([_e.eqEnabled, _e.eqGains]),
          builder: (_, __) {
            final g = _e.eqGains.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('🎚️ تفعيل المعادل الصوتي'),
                  value: _e.eqEnabled.value,
                  onChanged: (v) => _e.setEq(enabled: v),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final p in Hu92Engine.eqPresets.entries)
                      ActionChip(
                        label: Text(p.key),
                        onPressed: () => _e.setEq(gains: p.value, enabled: true),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 210,
                  child: Row(
                    children: [
                      for (var i = 0; i < 10; i++)
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(
                                child: RotatedBox(
                                  quarterTurns: 3,
                                  child: Slider(
                                    min: -12,
                                    max: 12,
                                    value: g[i].clamp(-12.0, 12.0).toDouble(),
                                    onChanged: (v) {
                                      final n = List<double>.of(g);
                                      n[i] = v;
                                      _e.eqGains.value = n;
                                    },
                                    onChangeEnd: (_) =>
                                        _e.setEq(gains: _e.eqGains.value, enabled: true),
                                  ),
                                ),
                              ),
                              Text(
                                Hu92Engine.eqFreqs[i] >= 1000
                                    ? '${Hu92Engine.eqFreqs[i] ~/ 1000}k'
                                    : '${Hu92Engine.eqFreqs[i]}',
                                style: const TextStyle(fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
