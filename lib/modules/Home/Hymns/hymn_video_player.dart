import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../core/styles/colors.dart';

/// Plays a hymn video from EITHER a YouTube link or a direct file URL
/// (e.g. a Cloudinary upload). It detects the source type and manages its
/// own controllers, so callers just embed `HymnVideoPlayer(url: ...)`.
///
/// YouTube links use `youtube_player_flutter`; direct files use the more
/// efficient `video_player` + `chewie` with a familiar control bar
/// (tap to play/pause, scrub, speed, fullscreen).
class HymnVideoPlayer extends StatefulWidget {
  final String url;
  const HymnVideoPlayer({super.key, required this.url});

  @override
  State<HymnVideoPlayer> createState() => _HymnVideoPlayerState();
}

class _HymnVideoPlayerState extends State<HymnVideoPlayer> {
  YoutubePlayerController? _yt;
  VideoPlayerController? _video;
  ChewieController? _chewie;
  bool _initError = false;

  bool get _isYouTube =>
      (YoutubePlayer.convertUrlToId(widget.url) ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    _setup();
  }

  void _setup() {
    if (_isYouTube) {
      final id = YoutubePlayer.convertUrlToId(widget.url) ?? '';
      _yt = YoutubePlayerController(
        initialVideoId: id,
        flags: const YoutubePlayerFlags(
          autoPlay: false,
          mute: false,
          enableCaption: true,
        ),
      );
    } else {
      final controller =
          VideoPlayerController.networkUrl(Uri.parse(widget.url));
      _video = controller;
      controller.initialize().then((_) {
        if (!mounted) return;
        setState(() {
          _chewie = ChewieController(
            videoPlayerController: controller,
            autoPlay: false,
            looping: false,
            allowFullScreen: true,
            allowPlaybackSpeedChanging: true,
            materialProgressColors: ChewieProgressColors(
              playedColor: AppColors.accent,
              handleColor: AppColors.accent,
              bufferedColor: Colors.white24,
              backgroundColor: Colors.white10,
            ),
          );
        });
      }).catchError((_) {
        if (mounted) setState(() => _initError = true);
      });
    }
  }

  void _disposeAll() {
    _yt?.dispose();
    _chewie?.dispose();
    _video?.dispose();
  }

  @override
  void dispose() {
    _disposeAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isYouTube && _yt != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: YoutubePlayer(
          controller: _yt!,
          showVideoProgressIndicator: true,
          progressIndicatorColor: AppColors.accent,
          progressColors: const ProgressBarColors(
            playedColor: AppColors.accent,
            handleColor: AppColors.accent,
            bufferedColor: Colors.white24,
            backgroundColor: Colors.white10,
          ),
          bottomActions: [
            const SizedBox(width: 8),
            CurrentPosition(),
            const SizedBox(width: 8),
            ProgressBar(isExpanded: true),
            const SizedBox(width: 8),
            RemainingDuration(),
            FullScreenButton(),
          ],
        ),
      );
    }

    if (_initError) {
      return _message('تعذّر تشغيل الفيديو');
    }

    if (_chewie != null && _video != null) {
      final ratio = _video!.value.aspectRatio == 0
          ? 16 / 9
          : _video!.value.aspectRatio;
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: ratio,
          child: Chewie(controller: _chewie!),
        ),
      );
    }

    return const AspectRatio(
      aspectRatio: 16 / 9,
      child: Center(child: CircularProgressIndicator(color: Colors.white)),
    );
  }

  Widget _message(String text) => AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(
          child: Text(
            text,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
          ),
        ),
      );
}
