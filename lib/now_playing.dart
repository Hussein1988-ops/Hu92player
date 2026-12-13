import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'engine.dart';
import 'home_page.dart';
import 'theme.dart';

final _e = Hu92Engine.instance;

String fmt(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// شريط التشغيل المصغر أسفل الشاشة
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.index, _e.queue]),
      builder: (context, _) {
        final c = _e.current;
        if (c == null) return const SizedBox.shrink();
        return Material(
          color: kCard,
          child: InkWell(
            onTap: () {
              if (c.isVideo) {
                openVideo(context);
              } else {
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const NowPlayingPage()));
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  Icon(c.isVideo ? Icons.movie : Icons.music_note, color: kAccent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(c.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  StreamBuilder<bool>(
                    stream: _e.player.stream.playing,
                    initialData: _e.player.state.playing,
                    builder: (_, s) => IconButton(
                      icon: Icon(
                          (s.data ?? false) ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      onPressed: () => _e.player.playOrPause(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () => _e.player.next(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// شاشة التشغيل الكاملة للصوت
class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pl = _e.player;
    return Scaffold(
      appBar: AppBar(
        title: const Text('قيد التشغيل'),
        actions: [
          IconButton(
            icon: const Icon(Icons.equalizer_rounded),
            onPressed: () => showEqualizer(context),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Spacer(),
            Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(40),
                gradient: const LinearGradient(
                    colors: [kAccent, Color(0xFF3B6FD4)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
              ),
              child: const Icon(Icons.music_note_rounded, size: 110, color: Colors.white),
            ),
            const SizedBox(height: 32),
            ListenableBuilder(
              listenable: Listenable.merge([_e.index, _e.queue]),
              builder: (_, __) => Text(
                _e.current?.title ?? '',
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
            const Spacer(),
            StreamBuilder<Duration>(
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
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                    iconSize: 34,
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
                  builder: (_, s) => IconButton.filled(
                    iconSize: 44,
                    style: IconButton.styleFrom(
                        backgroundColor: kAccent, foregroundColor: Colors.black),
                    icon: Icon((s.data ?? false)
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded),
                    onPressed: () => pl.playOrPause(),
                  ),
                ),
                IconButton(
                  iconSize: 30,
                  icon: const Icon(Icons.forward_10_rounded),
                  onPressed: () => pl.seek(pl.state.position + const Duration(seconds: 10)),
                ),
                IconButton(
                    iconSize: 34,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () => pl.next()),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: _e.shuffle,
                  builder: (_, v, __) => IconButton(
                    icon: Icon(Icons.shuffle_rounded, color: v ? kAccent : Colors.white54),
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
                      color: v == PlaylistMode.none ? Colors.white54 : kAccent,
                    ),
                    onPressed: _e.cycleRepeat,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.speed_rounded),
                  onPressed: () => showSpeedSheet(context),
                ),
                IconButton(
                  icon: const Icon(Icons.bedtime_outlined),
                  onPressed: () => showSleepSheet(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

void showSpeedSheet(BuildContext context) {
  const rates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0];
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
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
      ),
    ),
  );
}

void showSleepSheet(BuildContext context) {
  final opts = <String, Duration?>{
    '15 دقيقة': const Duration(minutes: 15),
    '30 دقيقة': const Duration(minutes: 30),
    'ساعة': const Duration(hours: 1),
    'إلغاء المؤقت': null,
  };
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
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
                  title: const Text('تفعيل المعادل الصوتي'),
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
