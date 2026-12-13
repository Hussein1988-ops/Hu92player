import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'engine.dart';
import 'library.dart';
import 'now_playing.dart';
import 'theme.dart';
import 'video_page.dart';
import 'widgets.dart';

final _e = Hu92Engine.instance;

// ───────────────────────── أدوات مساعدة ─────────────────────────

Future<String?> askText(BuildContext context, String title, {String hint = ''}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('موافق')),
      ],
    ),
  );
}

void _toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
}

Future<void> addToPlaylist(BuildContext context, Entry en) async {
  final names = _e.playlists.value.keys.toList();
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: kCard,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Text('➕', style: TextStyle(fontSize: 22)),
            title: const Text('قائمة جديدة'),
            onTap: () => Navigator.pop(ctx, '__new__'),
          ),
          for (final n in names)
            ListTile(
              leading: const Text('📋', style: TextStyle(fontSize: 22)),
              title: Text(n),
              onTap: () => Navigator.pop(ctx, n),
            ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  var name = choice;
  if (choice == '__new__') {
    final n = await askText(context, 'اسم القائمة');
    if (n == null || n.trim().isEmpty) return;
    name = n.trim();
  }
  await _e.addToPlaylist(name, en);
  if (context.mounted) _toast(context, '✅ أُضيفت إلى $name');
}

void openVideo(BuildContext context) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => const VideoPage()));
}

Future<void> playEntries(BuildContext context, List<Entry> list, int i) async {
  await _e.playList(list, i);
  if (list[i].isVideo && context.mounted) openVideo(context);
}

Future<void> _playAll(BuildContext context, List<Entry> items, bool shuffle) async {
  if (items.isEmpty) return;
  final l = List<Entry>.of(items);
  if (shuffle) l.shuffle();
  await _e.playList(l, 0);
  if (l.first.isVideo && context.mounted) openVideo(context);
}

String _subOf(Entry en) {
  final a = _e.artistOf(en);
  if (a.isNotEmpty) {
    final al = _e.albumOf(en);
    return al.isNotEmpty ? '$a • $al' : a;
  }
  return folderNameOf(en);
}

Widget _empty(String emoji, String title, String sub) {
  return Center(
    child: TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.5, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (_, v, c) => Transform.scale(scale: v, child: c),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 56)),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(sub,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54)),
          ],
        ),
      ),
    ),
  );
}

// ───────────────────────── قائمة الخيارات لكل عنصر ─────────────────────────

enum _Act { fav, queue, playlist, cover, clearCover }

class EntryMenu extends StatelessWidget {
  final Entry entry;
  const EntryMenu({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final en = entry;
    return PopupMenuButton<_Act>(
      icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
      onSelected: (a) async {
        switch (a) {
          case _Act.fav:
            await _e.toggleFav(en);
            break;
          case _Act.queue:
            await _e.enqueue(en);
            if (context.mounted) _toast(context, '⏭️ أُضيفت لقائمة الانتظار');
            break;
          case _Act.playlist:
            await addToPlaylist(context, en);
            break;
          case _Act.cover:
            {
              final ok = await _e.pickCover(en);
              if (ok && context.mounted) _toast(context, '🖼️ تم تعيين الصورة');
            }
            break;
          case _Act.clearCover:
            await _e.clearCover(en);
            break;
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _Act.fav,
          child: Text(_e.isFav(en.path) ? '💔 إزالة من المفضلة' : '❤️ إضافة للمفضلة'),
        ),
        const PopupMenuItem(value: _Act.queue, child: Text('⏭️ إضافة لقائمة الانتظار')),
        const PopupMenuItem(value: _Act.playlist, child: Text('📋 إضافة إلى قائمة تشغيل')),
        const PopupMenuItem(value: _Act.cover, child: Text('🖼️ تغيير الصورة')),
        if (_e.customCovers.containsKey(en.path))
          const PopupMenuItem(value: _Act.clearCover, child: Text('🧹 حذف الصورة المخصصة')),
      ],
    );
  }
}

// ───────────────────────── صف أغنية / فيديو ─────────────────────────

class MediaTile extends StatelessWidget {
  final List<Entry> list;
  final int index;
  final VoidCallback? onRemove;
  const MediaTile({super.key, required this.list, required this.index, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final en = list[index];
    final ac = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: Listenable.merge([_e.index, _e.queue, _e.favorites, _e.tagsVersion]),
      builder: (context, _) {
        final cur = _e.current;
        final playing = cur != null && cur.path == en.path;
        final sub = _subOf(en);
        final titleStyle = TextStyle(
          fontSize: 15,
          fontWeight: playing ? FontWeight.bold : FontWeight.w500,
          color: playing ? ac : Colors.white,
        );
        return FadeSlideIn(
          index: index,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: playing ? ac.withAlpha(32) : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => playEntries(context, list, index),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 4, 6),
                  child: Row(
                    children: [
                      CoverArt(entry: en, size: 52, radius: 14),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            playing
                                ? MarqueeText(_e.titleOf(en), style: titleStyle)
                                : Text(_e.titleOf(en),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: titleStyle),
                            if (sub.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.white54)),
                              ),
                          ],
                        ),
                      ),
                      if (playing)
                        StreamBuilder<bool>(
                          stream: _e.player.stream.playing,
                          initialData: _e.player.state.playing,
                          builder: (_, s) =>
                              EqBars(color: ac, active: s.data ?? false),
                        ),
                      if (_e.isFav(en.path))
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Text('❤️', style: TextStyle(fontSize: 13)),
                        ),
                      if (onRemove != null)
                        IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: onRemove)
                      else
                        EntryMenu(entry: en),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// بطاقة فيديو (شبكة)
class VideoCard extends StatelessWidget {
  final List<Entry> list;
  final int index;
  const VideoCard({super.key, required this.list, required this.index});

  @override
  Widget build(BuildContext context) {
    final en = list[index];
    return FadeSlideIn(
      index: index,
      child: GestureDetector(
        onTap: () => playEntries(context, list, index),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CoverArt(entry: en, radius: 0),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xCC000000)],
                    stops: [0.45, 1.0],
                  ),
                ),
              ),
              const Center(
                child: Icon(Icons.play_circle_fill_rounded,
                    size: 46, color: Colors.white70),
              ),
              PositionedDirectional(top: 0, end: 0, child: EntryMenu(entry: en)),
              PositionedDirectional(
                start: 12,
                end: 12,
                bottom: 10,
                child: MarqueeText(
                  _e.titleOf(en),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صف مجموعة (مجلد / فنان)
class GroupRow extends StatelessWidget {
  final int index;
  final String emoji;
  final String title;
  final String subtitle;
  final String seed;
  final bool round;
  final VoidCallback onTap;
  const GroupRow({
    super.key,
    required this.index,
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.seed,
    required this.onTap,
    this.round = false,
  });

  @override
  Widget build(BuildContext context) {
    final g = gradFor(seed);
    return FadeSlideIn(
      index: index,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: round ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius: round ? null : BorderRadius.circular(14),
                    gradient: LinearGradient(
                      colors: g,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 24)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Colors.white54)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left_rounded, color: Colors.white38),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── صفحة قائمة عامة ─────────────────────────

/// تُستخدم للمفضلة / المشغّلة مؤخراً / الأكثر تشغيلاً / مجلد / فنان / ألبوم
class MediaListPage extends StatelessWidget {
  final String title;
  final String emoji;
  final List<Entry> Function() getItems;
  final Listenable? listenable;
  const MediaListPage({
    super.key,
    required this.title,
    required this.emoji,
    required this.getItems,
    this.listenable,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: listenable ?? _e.tagsVersion,
      builder: (ctx, _) {
        final items = getItems();
        return Scaffold(
          appBar: AppBar(
            title: Text('$emoji $title'),
            actions: [
              if (items.isNotEmpty) ...[
                IconButton(
                  tooltip: 'تشغيل الكل',
                  icon: const Icon(Icons.play_arrow_rounded),
                  onPressed: () => _playAll(ctx, items, false),
                ),
                IconButton(
                  tooltip: 'عشوائي',
                  icon: const Icon(Icons.shuffle_rounded),
                  onPressed: () => _playAll(ctx, items, true),
                ),
              ],
            ],
          ),
          body: items.isEmpty
              ? _empty('🌱', 'لا يوجد شيء هنا بعد', 'ابدأ بتشغيل بعض الملفات')
              : ListView.builder(
                  itemExtent: 70,
                  itemCount: items.length,
                  itemBuilder: (_, i) => MediaTile(list: items, index: i),
                ),
          bottomNavigationBar: const MiniPlayer(),
        );
      },
    );
  }
}

// ───────────────────────── نافذة الألوان ─────────────────────────

void showThemeSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ValueListenableBuilder<int>(
          valueListenable: ThemeController.instance.palette,
          builder: (_, sel, __) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🎨 اختر لون التطبيق',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 18),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < kPalettes.length; i++)
                    GestureDetector(
                      onTap: () => ThemeController.instance.set(i, _e.prefs),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: 62,
                            height: 62,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [kPalettes[i].c1, kPalettes[i].c2],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              border: Border.all(
                                color: sel == i ? Colors.white : Colors.transparent,
                                width: 3,
                              ),
                              boxShadow: sel == i
                                  ? [
                                      BoxShadow(
                                        color: kPalettes[i].c1.withAlpha(120),
                                        blurRadius: 16,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(kPalettes[i].emoji,
                                style: const TextStyle(fontSize: 26)),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            kPalettes[i].name,
                            style: TextStyle(
                              fontSize: 12,
                              color: sel == i ? Colors.white : Colors.white54,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    ),
  );
}

// ───────────────────────── الصفحة الرئيسية ─────────────────────────

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool loading = true;
  int tab = 0;
  bool searching = false;
  String q = '';
  final TextEditingController _qc = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scan();
  }

  @override
  void dispose() {
    _qc.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() => loading = true);
    await Scanner.ensurePermissions();
    final list = await Scanner.scan(_e.extraRoots);
    if (!mounted) return;
    _e.allMedia.value = list;
    setState(() => loading = false);
    _e.indexTags(list);
  }

  Future<void> _menu(String v) async {
    if (v == 'rescan') {
      await _scan();
    } else if (v == 'folder') {
      final d = await FilePicker.platform.getDirectoryPath();
      if (d != null) {
        await _e.addRoot(d);
        await _scan();
      }
    } else if (v == 'file') {
      final r = await FilePicker.platform.pickFiles(type: FileType.any);
      final path = r?.files.single.path;
      if (path != null) {
        final name = path.split(RegExp(r'[\\/]')).last;
        final isV = RegExp(r'\.(mp4|mkv|avi|mov|wmv|flv|3gp|ts|m4v|webm|mpg|mpeg)$',
                caseSensitive: false)
            .hasMatch(path);
        await _e.playList([Entry(path, name, isV)], 0);
        if (isV && mounted) openVideo(context);
      }
    } else if (v == 'url') {
      final u = await askText(context, 'رابط مباشر', hint: 'https://...');
      if (u != null && u.trim().startsWith('http')) {
        final url = u.trim();
        await _e.playList([Entry(url, url, true)], 0);
        if (mounted) openVideo(context);
      }
    } else if (v == 'eq') {
      showEqualizer(context);
    } else if (v == 'sleep') {
      showSleepSheet(context);
    } else if (v == 'speed') {
      showSpeedSheet(context);
    } else if (v == 'theme') {
      showThemeSheet(context);
    } else if (v == 'about') {
      showAboutDialog(
        context: context,
        applicationName: 'Hu92player',
        applicationVersion: '1.1.0',
        applicationIcon: const Text('🎧', style: TextStyle(fontSize: 40)),
        children: const [Text('مشغل صوتيات وفيديو احترافي 💙')],
      );
    }
  }

  void _openList(String title, String emoji, List<Entry> Function() get,
      {Listenable? listenable}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MediaListPage(
            title: title, emoji: emoji, getItems: get, listenable: listenable),
      ),
    );
  }

  void _openFavorites() =>
      _openList('المفضلة', '❤️', () => _e.favorites.value, listenable: _e.favorites);
  void _openRecent() =>
      _openList('المشغّلة مؤخراً', '🕘', () => _e.history.value, listenable: _e.history);
  void _openMost() =>
      _openList('الأكثر تشغيلاً', '🔥', _e.mostPlayed, listenable: _e.history);

  // ───────── القائمة الجانبية ─────────
  Widget _dItem(int i, String emoji, String label, VoidCallback onTap) {
    return FadeSlideIn(
      index: i,
      child: ListTile(
        leading: Text(emoji, style: const TextStyle(fontSize: 24)),
        title: Text(label),
        onTap: () {
          Navigator.pop(context);
          onTap();
        },
      ),
    );
  }

  Widget _drawer() {
    final cs = Theme.of(context).colorScheme;
    return Drawer(
      backgroundColor: kBg,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(
                20, MediaQuery.of(context).padding.top + 24, 20, 20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cs.secondary, cs.primary],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('🎧', style: TextStyle(fontSize: 46)),
                SizedBox(height: 8),
                Text('Hu92player',
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white)),
                SizedBox(height: 2),
                Text('مشغل صوتيات وفيديو',
                    style: TextStyle(color: Colors.white70)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          _dItem(0, '❤️', 'المفضلة', _openFavorites),
          _dItem(1, '🕘', 'المشغّلة مؤخراً', _openRecent),
          _dItem(2, '🔥', 'الأكثر تشغيلاً', _openMost),
          _dItem(3, '📋', 'قوائم التشغيل', () => setState(() => tab = 3)),
          const Divider(color: Colors.white12),
          _dItem(4, '🎚️', 'المعادل الصوتي', () => _menu('eq')),
          _dItem(5, '🌙', 'مؤقت النوم', () => _menu('sleep')),
          _dItem(6, '⚡', 'سرعة التشغيل', () => _menu('speed')),
          _dItem(7, '🎨', 'الألوان والثيمات', () => _menu('theme')),
          const Divider(color: Colors.white12),
          _dItem(8, '📂', 'إضافة مجلد', () => _menu('folder')),
          _dItem(9, '📄', 'فتح ملف', () => _menu('file')),
          _dItem(10, '🔗', 'فتح رابط', () => _menu('url')),
          _dItem(11, '🔄', 'إعادة المسح', () => _menu('rescan')),
          const Divider(color: Colors.white12),
          _dItem(12, 'ℹ️', 'حول التطبيق', () => _menu('about')),
        ],
      ),
    );
  }

  // ───────── أدوات القوائم ─────────
  List<Entry> _audioItems() {
    final qq = q.trim().toLowerCase();
    final l = _e.allMedia.value.where((x) {
      if (x.isVideo) return false;
      if (qq.isEmpty) return true;
      return _e.titleOf(x).toLowerCase().contains(qq) ||
          _e.artistOf(x).toLowerCase().contains(qq) ||
          x.title.toLowerCase().contains(qq);
    }).toList();
    l.sort((a, b) =>
        _e.titleOf(a).toLowerCase().compareTo(_e.titleOf(b).toLowerCase()));
    return l;
  }

  Map<String, List<Entry>> _groupAudio(String Function(Entry) key) {
    final qq = q.trim().toLowerCase();
    final m = <String, List<Entry>>{};
    for (final x in _e.allMedia.value) {
      if (x.isVideo) continue;
      var k = key(x).trim();
      if (k.isEmpty) k = 'غير معروف';
      m.putIfAbsent(k, () => <Entry>[]).add(x);
    }
    if (qq.isNotEmpty) m.removeWhere((k, v) => !k.toLowerCase().contains(qq));
    return m;
  }

  List<String> _sortedNames(Map<String, List<Entry>> m) {
    final names = m.keys.toList();
    names.sort((a, b) {
      if (a == 'غير معروف') return 1;
      if (b == 'غير معروف') return -1;
      return a.toLowerCase().compareTo(b.toLowerCase());
    });
    return names;
  }

  Widget _indexBanner() {
    return ValueListenableBuilder<bool>(
      valueListenable: _e.indexing,
      builder: (_, v, __) => AnimatedSize(
        duration: const Duration(milliseconds: 250),
        child: v
            ? const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  children: [
                    LinearProgressIndicator(minHeight: 3),
                    SizedBox(height: 4),
                    Text('🔍 جارٍ قراءة أسماء الفنانين والألبومات...',
                        style: TextStyle(fontSize: 11, color: Colors.white54)),
                  ],
                ),
              )
            : const SizedBox(width: double.infinity),
      ),
    );
  }

  Widget _playBar(List<Entry> items) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _playAll(context, items, false),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('تشغيل الكل (${items.length})'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _playAll(context, items, true),
              icon: const Icon(Icons.shuffle_rounded),
              label: const Text('عشوائي 🔀'),
            ),
          ),
        ],
      ),
    );
  }

  // ───────── قسم الموسيقى ─────────
  Widget _musicPage() {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            tabs: [
              Tab(text: '🎵 الأغاني'),
              Tab(text: '🎤 الفنانون'),
              Tab(text: '💿 الألبومات'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [_songsTab(), _artistsTab(), _albumsTab()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _songsTab() {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.allMedia, _e.tagsVersion]),
      builder: (_, __) {
        if (loading) return const Center(child: CircularProgressIndicator());
        final items = _audioItems();
        if (items.isEmpty) {
          return _empty('🎵', 'لا توجد أغاني', 'أضف مجلداً من القائمة الجانبية 📂');
        }
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _indexBanner()),
            SliverToBoxAdapter(child: _playBar(items)),
            SliverFixedExtentList(
              itemExtent: 70,
              delegate: SliverChildBuilderDelegate(
                (c, i) => MediaTile(list: items, index: i),
                childCount: items.length,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        );
      },
    );
  }

  Widget _artistsTab() {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.allMedia, _e.tagsVersion]),
      builder: (_, __) {
        if (loading) return const Center(child: CircularProgressIndicator());
        final groups = _groupAudio((x) => _e.artistOf(x));
        final names = _sortedNames(groups);
        return Column(
          children: [
            _indexBanner(),
            Expanded(
              child: names.isEmpty
                  ? _empty('🎤', 'لا يوجد فنانون بعد', 'تظهر الأسماء بعد قراءة وسوم الأغاني')
                  : ListView.builder(
                      itemCount: names.length,
                      itemBuilder: (_, i) {
                        final n = names[i];
                        final list = groups[n]!;
                        return GroupRow(
                          index: i,
                          emoji: '🎤',
                          title: n,
                          subtitle: '${list.length} أغنية',
                          seed: n,
                          round: true,
                          onTap: () => _openList(n, '🎤', () => list),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _albumsTab() {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.allMedia, _e.tagsVersion]),
      builder: (_, __) {
        if (loading) return const Center(child: CircularProgressIndicator());
        final groups = _groupAudio((x) => _e.albumOf(x));
        final names = _sortedNames(groups);
        return Column(
          children: [
            _indexBanner(),
            Expanded(
              child: names.isEmpty
                  ? _empty('💿', 'لا توجد ألبومات بعد', 'تظهر الأسماء بعد قراءة وسوم الأغاني')
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 180,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.8,
                      ),
                      itemCount: names.length,
                      itemBuilder: (_, i) {
                        final n = names[i];
                        final list = groups[n]!;
                        final artist = _e.artistOf(list.first);
                        return FadeSlideIn(
                          index: i,
                          child: GestureDetector(
                            onTap: () => _openList(n, '💿', () => list),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: CoverArt(entry: list.first, radius: 18)),
                                const SizedBox(height: 6),
                                Text(n,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w600)),
                                Text(artist.isEmpty ? '${list.length} أغنية' : artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.white54)),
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
    );
  }

  // ───────── قسم الفيديو ─────────
  Widget _videosPage() {
    return ListenableBuilder(
      listenable: _e.allMedia,
      builder: (_, __) {
        if (loading) return const Center(child: CircularProgressIndicator());
        final qq = q.trim().toLowerCase();
        final items = _e.allMedia.value
            .where((x) => x.isVideo && (qq.isEmpty || x.title.toLowerCase().contains(qq)))
            .toList();
        if (items.isEmpty) {
          return _empty('🎬', 'لا توجد فيديوهات', 'أضف مجلداً من القائمة الجانبية 📂');
        }
        return GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.3,
          ),
          itemCount: items.length,
          itemBuilder: (_, i) => VideoCard(list: items, index: i),
        );
      },
    );
  }

  // ───────── قسم المجلدات ─────────
  Widget _foldersPage() {
    return ListenableBuilder(
      listenable: _e.allMedia,
      builder: (_, __) {
        if (loading) return const Center(child: CircularProgressIndicator());
        final qq = q.trim().toLowerCase();
        final groups = groupByFolder(_e.allMedia.value);
        final dirs = groups.keys.where((d) {
          if (qq.isEmpty) return true;
          return d.toLowerCase().contains(qq);
        }).toList();
        dirs.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        if (dirs.isEmpty) {
          return _empty('📁', 'لا توجد مجلدات', 'أضف مجلداً من القائمة الجانبية 📂');
        }
        return ListView.builder(
          itemCount: dirs.length,
          itemBuilder: (_, i) {
            final d = dirs[i];
            final list = groups[d]!;
            final name = folderNameOf(list.first);
            return GroupRow(
              index: i,
              emoji: '📁',
              title: name,
              subtitle: '${list.length} ملف',
              seed: d,
              onTap: () => _openList(name, '📁', () => list),
            );
          },
        );
      },
    );
  }

  // ───────── قسم مكتبتي ─────────
  Widget _quickCard(String emoji, String title, int count, List<Color> colors,
      VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 108,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 30)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: Colors.white)),
                  Text('$count عنصر',
                      style: const TextStyle(fontSize: 11, color: Colors.white70)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _libraryPage() {
    return ListenableBuilder(
      listenable: Listenable.merge([_e.favorites, _e.history, _e.playlists]),
      builder: (_, __) {
        final m = _e.playlists.value;
        final names = m.keys.toList();
        return ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  _quickCard('❤️', 'المفضلة', _e.favorites.value.length,
                      const [Color(0xFFFF4D79), Color(0xFFB0124A)], _openFavorites),
                  const SizedBox(width: 10),
                  _quickCard('🕘', 'مؤخراً', _e.history.value.length,
                      const [Color(0xFF5B7CFF), Color(0xFF2A3FB5)], _openRecent),
                  const SizedBox(width: 10),
                  _quickCard('🔥', 'الأكثر', _e.mostPlayed().length,
                      const [Color(0xFFFF9248), Color(0xFFD1431B)], _openMost),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
              child: Text('📋 قوائم التشغيل',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Text('➕', style: TextStyle(fontSize: 24)),
              title: const Text('قائمة تشغيل جديدة'),
              onTap: () async {
                final n = await askText(context, 'اسم القائمة');
                if (n != null && n.trim().isNotEmpty) {
                  await _e.createPlaylist(n.trim());
                }
              },
            ),
            for (var i = 0; i < names.length; i++)
              GroupRow(
                index: i,
                emoji: '📋',
                title: names[i],
                subtitle: '${m[names[i]]!.length} عنصر',
                seed: names[i],
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PlaylistPage(name: names[i])),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _page() {
    switch (tab) {
      case 0:
        return _musicPage();
      case 1:
        return _videosPage();
      case 2:
        return _foldersPage();
      default:
        return _libraryPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      drawer: _drawer(),
      appBar: AppBar(
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: searching
              ? TextField(
                  key: const ValueKey('search'),
                  controller: _qc,
                  autofocus: true,
                  onChanged: (v) => setState(() => q = v),
                  decoration: const InputDecoration(
                    hintText: '🔎 بحث...',
                    border: InputBorder.none,
                  ),
                )
              : ShaderMask(
                  key: const ValueKey('logo'),
                  shaderCallback: (r) =>
                      LinearGradient(colors: [cs.primary, cs.secondary]).createShader(r),
                  child: const Text('Hu92player 🎧',
                      style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
        ),
        actions: [
          if (tab != 3)
            IconButton(
              icon: Icon(searching ? Icons.close_rounded : Icons.search_rounded),
              onPressed: () => setState(() {
                searching = !searching;
                if (!searching) {
                  q = '';
                  _qc.clear();
                }
              }),
            ),
          IconButton(
            tooltip: 'الألوان',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => showThemeSheet(context),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero)
                .animate(anim),
            child: child,
          ),
        ),
        child: KeyedSubtree(key: ValueKey(tab), child: _page()),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.music_note_outlined),
                selectedIcon: Icon(Icons.music_note_rounded),
                label: 'الموسيقى',
              ),
              NavigationDestination(
                icon: Icon(Icons.movie_outlined),
                selectedIcon: Icon(Icons.movie_rounded),
                label: 'الفيديو',
              ),
              NavigationDestination(
                icon: Icon(Icons.folder_outlined),
                selectedIcon: Icon(Icons.folder_rounded),
                label: 'المجلدات',
              ),
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music_rounded),
                label: 'مكتبتي',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── صفحة قائمة تشغيل ─────────────────────────

class PlaylistPage extends StatelessWidget {
  final String name;
  const PlaylistPage({super.key, required this.name});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, List<Entry>>>(
      valueListenable: _e.playlists,
      builder: (ctx, m, _) {
        final items = m[name] ?? <Entry>[];
        return Scaffold(
          appBar: AppBar(
            title: Text('📋 $name'),
            actions: [
              IconButton(
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: items.isEmpty ? null : () => _playAll(ctx, items, false),
              ),
              IconButton(
                icon: const Icon(Icons.shuffle_rounded),
                onPressed: items.isEmpty ? null : () => _playAll(ctx, items, true),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  await _e.deletePlaylist(name);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ],
          ),
          body: items.isEmpty
              ? _empty('🪹', 'القائمة فارغة', 'أضف أغاني من قائمة ⋮ بجانب كل ملف')
              : ListView.builder(
                  itemExtent: 70,
                  itemCount: items.length,
                  itemBuilder: (_, i) => MediaTile(
                    list: items,
                    index: i,
                    onRemove: () => _e.removeFromPlaylist(name, items[i]),
                  ),
                ),
          bottomNavigationBar: const MiniPlayer(),
        );
      },
    );
  }
}
