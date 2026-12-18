import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../services/storage_service.dart';
import '../widgets/video_player_item.dart';
import 'video_feed_screen.dart';

/// Unseen videos one at a time: swipe right = keep (counts a view), swipe left = Recycle Bin.
class FilterScreen extends StatefulWidget {
  final List<File> videos;
  final List<String> bin;

  const FilterScreen({super.key, required this.videos, required this.bin});

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  final _storage = StorageService();
  late final List<String> _bin = List.of(widget.bin);
  final Map<int, VideoPlayerController> _controllers = {};
  int _index = 0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _updateControllers();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Keep only the current and next video loaded.
  void _updateControllers() {
    for (final i in _controllers.keys.where((i) => i < _index || i > _index + 1).toList()) {
      _controllers.remove(i)!.dispose();
    }
    for (var i = _index; i <= _index + 1 && i < widget.videos.length; i++) {
      if (_controllers.containsKey(i)) continue;
      final ctrl = VideoPlayerController.file(widget.videos[i]);
      if (StorageService.isMuted(widget.videos[i].path)) ctrl.setVolume(0);
      _controllers[i] = ctrl;
      ctrl
          .initialize()
          .then((_) {
            if (!mounted || _controllers[i] != ctrl) return;
            ctrl.setLooping(true);
            if (i == _index) ctrl.play();
            setState(() {});
          })
          .catchError((_) {}); // unplayable file: spinner stays, user can still swipe it away
    }
    _controllers[_index]?.play();
  }

  void _onSwiped(DismissDirection dir) {
    final path = widget.videos[_index].path;
    if (dir == DismissDirection.startToEnd) {
      if (VideoFeedScreen.countedThisRun.add(path)) _storage.recordView(path);
    } else {
      _bin.add(path);
      _storage.setList(StorageService.recycleBinKey, _bin);
    }
    setState(() => _index++);
    _updateControllers();
  }

  Widget _swipeBg(Color color, IconData icon, String label, Alignment align) => Container(
    color: color,
    alignment: align,
    padding: const EdgeInsets.symmetric(horizontal: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 48),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_index >= widget.videos.length) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_outline, color: Colors.white70, size: 64),
              const SizedBox(height: 16),
              const Text('Semua video sudah difilter', style: TextStyle(color: Colors.white, fontSize: 16)),
              const SizedBox(height: 24),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kembali')),
            ],
          ),
        ),
      );
    }

    final path = widget.videos[_index].path;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Dismissible(
        key: ValueKey(path),
        onDismissed: _onSwiped,
        background: _swipeBg(Colors.green.shade700, Icons.check, 'Pertahankan', Alignment.centerLeft),
        secondaryBackground: _swipeBg(Colors.red.shade700, Icons.delete_outline, 'Recycle Bin', Alignment.centerRight),
        child: VideoPlayerItem(
          controller: _controllers[_index],
          isActive: true,
          path: path,
          position: _index + 1,
          total: widget.videos.length,
          allTimeViews: 0,
          weeklyViews: 0,
          onShowQueue: null,
          onHome: () => Navigator.pop(context),
        ),
      ),
    );
  }
}
