import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'engine.dart';
import 'library.dart';
import 'now_playing.dart';
import 'theme.dart';
import 'video_page.dart';

final _e = Hu92Engine.instance;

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
            leading: const Icon(Icons.add),
            title: const Text('قائمة جديدة'),
            onTap: () => Navigator.pop(ctx, '__new__'),
          ),
          for (final n in names)
            ListTile(
              leading: const Icon(Icons.queue_music),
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
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('أُضيفت إلى $name')));
  }
}

void openVideo(BuildContext context) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => const VideoPage()));
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Entry> all = [];
  bool loading = true;
  int tab = 0;
  String q = '';

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() => loading = true);
    await Scanner.ensurePermissions();
    final list = await Scanner.scan(_e.extraRoots);
    if (!mounted) return;
    setState(() {
      all = list;
      loading = false;
    });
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
    }
  }

  Future<void> _play(List<Entry> list, int i) async {
    await _e.playList(list, i);
    if (list[i].isVideo && mounted) openVideo(context);
  }

  Widget _mediaList(bool video) {
    final items = all
        .where((x) =>
            x.isVideo == video &&
            (q.isEmpty || x.title.toLowerCase().contains(q.toLowerCase())))
        .toList();
    if (loading) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return const Center(
          child: Text('لا توجد ملفات. أضف مجلداً من القائمة ⋮',
              style: TextStyle(color: Colors.white54)));
    }
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (_, i) {
        final en = items[i];
        return ListTile(
          leading: Icon(video ? Icons.movie_rounded : Icons.music_note_rounded,
              color: kAccent),
          title: Text(en.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: IconButton(
            icon: const Icon(Icons.playlist_add),
            onPressed: () => addToPlaylist(context, en),
          ),
          onTap: () => _play(items, i),
        );
      },
    );
  }

  Widget _playlistsTab() {
    return ValueListenableBuilder<Map<String, List<Entry>>>(
      valueListenable: _e.playlists,
      builder: (_, m, __) {
        final names = m.keys.toList();
        return ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.add_circle_outline, color: kAccent),
              title: const Text('قائمة تشغيل جديدة'),
              onTap: () async {
                final n = await askText(context, 'اسم القائمة');
                if (n != null && n.trim().isNotEmpty) {
                  final m2 = Map<String, List<Entry>>.of(_e.playlists.value);
                  m2.putIfAbsent(n.trim(), () => <Entry>[]);
                  _e.playlists.value = m2;
                }
              },
            ),
            for (final n in names)
              ListTile(
                leading: const Icon(Icons.queue_music, color: kAccent),
                title: Text(n),
                subtitle: Text('${m[n]!.length} عنصر'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PlaylistPage(name: n)),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_mediaList(false), _mediaList(true), _playlistsTab()];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hu92player',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          PopupMenuButton<String>(
            onSelected: _menu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'folder', child: Text('إضافة مجلد')),
              PopupMenuItem(value: 'file', child: Text('فتح ملف')),
              PopupMenuItem(value: 'url', child: Text('فتح رابط')),
              PopupMenuItem(value: 'rescan', child: Text('إعادة المسح')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (tab < 2)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: TextField(
                onChanged: (v) => setState(() => q = v),
                decoration: InputDecoration(
                  hintText: 'بحث',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: kCard,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          Expanded(child: pages[tab]),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.music_note), label: 'صوتيات'),
              NavigationDestination(icon: Icon(Icons.movie), label: 'فيديو'),
              NavigationDestination(icon: Icon(Icons.queue_music), label: 'القوائم'),
            ],
          ),
        ],
      ),
    );
  }
}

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
            title: Text(name),
            actions: [
              IconButton(
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: items.isEmpty
                    ? null
                    : () async {
                        await _e.playList(items, 0);
                        if (items.first.isVideo && ctx.mounted) openVideo(ctx);
                      },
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
              ? const Center(
                  child: Text('القائمة فارغة', style: TextStyle(color: Colors.white54)))
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) => ListTile(
                    leading: Icon(
                        items[i].isVideo ? Icons.movie_rounded : Icons.music_note_rounded,
                        color: kAccent),
                    title: Text(items[i].title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => _e.removeFromPlaylist(name, items[i]),
                    ),
                    onTap: () async {
                      await _e.playList(items, i);
                      if (items[i].isVideo && ctx.mounted) openVideo(ctx);
                    },
                  ),
                ),
        );
      },
    );
  }
}
