import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme.dart';

/// Plays a dish clip on tap. Where in-app playback is not supported (such as
/// Windows) or fails, tapping opens the video in the browser instead.
class DishVideo extends StatefulWidget {
  const DishVideo({super.key, required this.url});

  final String url;

  @override
  State<DishVideo> createState() => _DishVideoState();
}

class _DishVideoState extends State<DishVideo> {
  late final VideoPlayerController _controller =
      VideoPlayerController.networkUrl(Uri.parse(widget.url));
  var _hasFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(true);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _hasFailed = true);
    }
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  Future<void> _onTap() async {
    if (_hasFailed) {
      await launchUrl(Uri.parse(widget.url));
    } else if (_controller.value.isInitialized) {
      await (_controller.value.isPlaying
          ? _controller.pause()
          : _controller.play());
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final video = _controller.value;
    return AspectRatio(
      aspectRatio: video.isInitialized ? video.aspectRatio : 16 / 9,
      child: InkWell(
        onTap: _onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Palette.mist),
            if (video.isInitialized) VideoPlayer(_controller),
            if (!video.isPlaying)
              const Icon(Icons.play_circle_fill_rounded, size: 56),
          ],
        ),
      ),
    );
  }
}
