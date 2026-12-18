import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../services/file_service.dart';
import '../services/permission_service.dart';
import '../services/storage_service.dart';
import 'video_feed_screen.dart';

/// Thumbnail grid for a virtual folder: Quick Access or Recycle Bin ([isBin]).
/// Long-press a tile to start selecting.
class GalleryScreen extends StatefulWidget {
  final bool isBin;

  const GalleryScreen({super.key, required this.isBin});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  final _storage = StorageService();
  late final _key = widget.isBin ? StorageService.recycleBinKey : StorageService.quickAccessKey;
  List<String>? _paths;
  final _selected = <String>{};
  final _thumbs = <String, Future<String?>>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await _storage.getList(_key);
    final existing = all.where((path) => File(path).existsSync()).toList();
    if (existing.length != all.length) await _storage.setList(_key, existing);
    if (!mounted) return;
    setState(() {
      _paths = existing;
      _selected.retainAll(existing);
    });
  }

  Future<void> _removeSelected(String message) async {
    final left = _paths!.where((path) => !_selected.contains(path)).toList();
    final n = _selected.length;
    await _storage.setList(_key, left);
    if (!mounted) return;
    setState(() {
      _paths = left;
      _selected.clear();
    });
    _snack('$n video $message');
  }

  Future<void> _deleteSelected() async {
    final n = _selected.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus permanen $n video?'),
        content: const Text('File video akan dihapus dari penyimpanan dan tidak bisa dikembalikan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!await PermissionService().requestDeletePermission()) {
      _snack('Izinkan "Akses semua file" untuk Reelo agar bisa menghapus video');
      return;
    }

    final deleted = <String>[];
    for (final path in _selected) {
      try {
        await File(path).delete();
        deleted.add(path);
      } catch (_) {}
    }
    await FileService.scan(deleted);
    final left = _paths!.where((path) => !deleted.contains(path)).toList();
    await _storage.setList(_key, left);
    if (!mounted) return;
    setState(() {
      _paths = left;
      _selected.clear();
    });
    final failed = n - deleted.length;
    _snack('${deleted.length} video dihapus${failed > 0 ? ' · $failed gagal' : ''}');
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _play(int index) async {
    final views = await _storage.loadViews();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoFeedScreen(videos: _paths!.map(File.new).toList(), views: views, initialIndex: index),
      ),
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _load(); // bookmarks may have been toggled in the feed
  }

  void _toggle(String path) => setState(() => _selected.contains(path) ? _selected.remove(path) : _selected.add(path));

  @override
  Widget build(BuildContext context) {
    final paths = _paths;
    final selecting = _selected.isNotEmpty;
    final title = widget.isBin ? 'Recycle Bin' : 'Quick Access';

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: selecting
              ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_selected.clear))
              : null,
          title: Text(selecting ? '${_selected.length} dipilih' : '$title${paths == null ? '' : ' · ${paths.length}'}'),
          actions: [
            if (selecting) ...[
              IconButton(
                tooltip: 'Pilih semua',
                icon: const Icon(Icons.select_all),
                onPressed: () => setState(() => _selected.addAll(paths!)),
              ),
              if (widget.isBin) ...[
                IconButton(
                  tooltip: 'Pulihkan',
                  icon: const Icon(Icons.restore),
                  onPressed: () => _removeSelected('dipulihkan'),
                ),
                IconButton(
                  tooltip: 'Hapus permanen',
                  icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                  onPressed: _deleteSelected,
                ),
              ] else
                IconButton(
                  tooltip: 'Keluarkan dari Quick Access',
                  icon: const Icon(Icons.bookmark_remove),
                  onPressed: () => _removeSelected('dikeluarkan dari Quick Access'),
                ),
            ],
          ],
        ),
        body: paths == null
            ? const Center(child: CircularProgressIndicator(color: Colors.white54))
            : paths.isEmpty
            ? Center(
                child: Text(
                  widget.isBin
                      ? 'Recycle Bin kosong.\nGeser kiri di mode Filter untuk menambahkan.'
                      : 'Belum ada video.\nPause video lalu tekan ikon bookmark.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54),
                ),
              )
            : GridView.builder(
                padding: const EdgeInsets.all(2),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                  childAspectRatio: 9 / 16,
                ),
                itemCount: paths.length,
                itemBuilder: (_, i) {
                  final path = paths[i];
                  final selected = _selected.contains(path);
                  return GestureDetector(
                    onTap: () => selecting ? _toggle(path) : _play(i),
                    onLongPress: () => _toggle(path),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Thumb(_thumbs.putIfAbsent(path, () => FileService.thumbnail(path))),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black87],
                              ),
                            ),
                            child: Text(
                              p.basename(path),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 11),
                            ),
                          ),
                        ),
                        if (selecting) ...[
                          if (selected) const ColoredBox(color: Color(0x66000000)),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Icon(
                              selected ? Icons.check_circle : Icons.radio_button_unchecked,
                              color: selected ? Colors.lightBlueAccent : Colors.white70,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  final Future<String?> future;

  const _Thumb(this.future);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: future,
      builder: (_, snap) {
        final file = snap.data;
        if (file != null) return Image.file(File(file), fit: BoxFit.cover, gaplessPlayback: true);
        return ColoredBox(
          color: const Color(0xFF1C1C1C),
          child: snap.connectionState == ConnectionState.done
              ? const Icon(Icons.movie, color: Colors.white24, size: 32)
              : null,
        );
      },
    );
  }
}
