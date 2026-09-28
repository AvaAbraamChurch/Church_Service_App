// video_player_service.dart

import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

class VideoPlayerService {
  /// Create controller
  static YoutubePlayerController createController({
    required String videoId,
    bool autoPlay = false,
    bool mute = false,
  }) {
    return YoutubePlayerController(
      initialVideoId: videoId,
      flags: YoutubePlayerFlags(
        autoPlay: autoPlay,
        mute: mute,
        enableCaption: true,
        isLive: false,
      ),
    );
  }

  /// Build player widget
  // Brand gold — matches AppColors.accent (brown300).
  static const Color _accent = Color(0xFFD3A34E);

  /// Build player widget with the built-in, easy-to-use control bar
  /// (tap to play/pause, scrub, playback speed, fullscreen).
  static Widget buildPlayer({
    required YoutubePlayerController controller,
    bool showProgressIndicator = true,
  }) {
    return YoutubePlayer(
      controller: controller,
      showVideoProgressIndicator: showProgressIndicator,
      progressIndicatorColor: _accent,
      progressColors: const ProgressBarColors(
        playedColor: _accent,
        handleColor: _accent,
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
        PlaybackSpeedButton(),
        FullScreenButton(),
      ],
    );
  }

  /// Extract video ID from URL
  static String extractVideoId(String url) {
    return YoutubePlayer.convertUrlToId(url) ?? '';
  }

  /// Dispose controller
  static void dispose(YoutubePlayerController controller) {
    controller.dispose();
  }
}