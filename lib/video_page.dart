import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'engine.dart';
import 'now_playing.dart';
import 'theme.dart';
import 'widgets.dart';

final _e = Hu92Engine.instance;

String _trackLabel(String id, String? title, String? language) {
  if (id == 'auto') return 'تلقائي';
  if (id == 'no') return 'بدون';
  final parts = [if (title != null) title, if (language != null) language];
  return parts.isEmpty ? 'مسار $id' : parts.join(' · ');
}

void _showTracks(BuildContext context) {
  final pl = _e.player;
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    isScrollControlled: true,
    builder: (_) => StatefulBuilder(
      builder: (ctx, setS) {
        final tracks = pl.state.tracks;
        final cur = pl.state.track;
        final ac = Theme.of(ctx).colorScheme.primary;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('المسار الصوتي',
                    style: TextStyle(color: ac, fontWeight: FontWeight.bold)),
              ),
              for (final t in tracks.audio)
                ListTile(
                  dense: true,
                  title: Text(_trackLabel(t.id, t.title, t.language)),
                  trailing: cur.audio.id == t.id
                      ? Icon(Icons.check, color: ac)
                      : null,
                  onTap: () async {
                    await pl.setAudioTrack(t);
                    setS(() {});
                  },
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('الترجمة',
                    style: TextStyle(color: ac, fontWeight: FontWeight.bold)),
              ),
              for (final t in tracks.subtitle)
                ListTile(
                  dense: true,
                  title: Text(_trackLabel(t.id, t.title, t.language)),
                  trailing: cur.subtitle.id == t.id
                      ? Icon(Icons.check, color: ac)
                      : null,
                  onTap: () async {
                    await pl.setSubtitleTrack(t);
                    setS(() {});
                  },
                ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.subtitles_outlined),
                title: const Text('إضافة ترجمة من ملف (srt / ass ...)'),
                onTap: () async {
                  final r = await FilePicker.platform.pickFiles(type: FileType.any);
                  final path = r?.files.single.path;
                  if (path != null) {
                    await pl.setSubtitleTrack(SubtitleTrack.uri(path));
                    setS(() {});
                  }
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// اسم الفيديو يتحرك في الشريط العلوي إذا كان طويلاً
Widget _titleBar() => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: ListenableBuilder(
          listenable: Listenable.merge([_e.index, _e.queue]),
          builder: (_, __) {
            final c = _e.current;
            return MarqueeText(
              c == null ? '' : _e.titleOf(c),
              style: const TextStyle(
                  color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
            );
          },
        ),
      ),
    );

class VideoPage extends StatelessWidget {
  const VideoPage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tracksBtn(BuildContext c) => IconButton(
          icon: const Icon(Icons.subtitles_rounded, color: Colors.white),
          onPressed: () => _showTracks(c),
        );
    Widget speedBtn(BuildContext c) => IconButton(
          icon: const Icon(Icons.speed_rounded, color: Colors.white),
          onPressed: () => showSpeedSheet(c),
        );

    final normal = MaterialVideoControlsThemeData(
      volumeGesture: true,
      brightnessGesture: true,
      seekGesture: true,
      speedUpOnLongPress: true,
      topButtonBar: [
        IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.maybePop(context),
        ),
        _titleBar(),
        Builder(builder: tracksBtn),
        Builder(builder: speedBtn),
      ],
    );
    final full = MaterialVideoControlsThemeData(
      volumeGesture: true,
      brightnessGesture: true,
      seekGesture: true,
      speedUpOnLongPress: true,
      topButtonBar: [
        _titleBar(),
        Builder(builder: tracksBtn),
        Builder(builder: speedBtn),
      ],
    );
    final desktop = MaterialDesktopVideoControlsThemeData(
      topButtonBar: [
        IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.maybePop(context),
        ),
        _titleBar(),
        Builder(builder: tracksBtn),
        Builder(builder: speedBtn),
      ],
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: MaterialVideoControlsTheme(
        normal: normal,
        fullscreen: full,
        child: MaterialDesktopVideoControlsTheme(
          normal: desktop,
          fullscreen: desktop,
          child: Video(
            controller: _e.controller,
            controls: AdaptiveVideoControls,
          ),
        ),
      ),
    );
  }
}
