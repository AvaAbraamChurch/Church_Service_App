import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../stitch_widgets.dart';

/// What the controls need from a player. Implemented for `video_player`
/// (uploaded files) and `youtube_player_flutter`, so both get the same
/// controls.
abstract class VideoControlsAdapter implements Listenable {
  Duration get position;
  Duration get duration;
  bool get isPlaying;
  bool get isBuffering;
  double get speed;
  void play();
  void pause();
  void seekTo(Duration d);
  void setSpeed(double s);
}

class VideoPlayerAdapter implements VideoControlsAdapter {
  final VideoPlayerController c;
  VideoPlayerAdapter(this.c);
  @override
  void addListener(VoidCallback l) => c.addListener(l);
  @override
  void removeListener(VoidCallback l) => c.removeListener(l);
  @override
  Duration get position => c.value.position;
  @override
  Duration get duration => c.value.duration;
  @override
  bool get isPlaying => c.value.isPlaying;
  @override
  bool get isBuffering => c.value.isBuffering;
  @override
  double get speed => c.value.playbackSpeed;
  @override
  void play() => c.play();
  @override
  void pause() => c.pause();
  @override
  void seekTo(Duration d) => c.seekTo(d);
  @override
  void setSpeed(double s) => c.setPlaybackSpeed(s);
}

class YouTubeAdapter implements VideoControlsAdapter {
  final YoutubePlayerController c;
  YouTubeAdapter(this.c);
  @override
  void addListener(VoidCallback l) => c.addListener(l);
  @override
  void removeListener(VoidCallback l) => c.removeListener(l);
  @override
  Duration get position => c.value.position;
  @override
  Duration get duration => c.metadata.duration;
  @override
  bool get isPlaying => c.value.isPlaying;
  @override
  bool get isBuffering => c.value.playerState == PlayerState.buffering;
  @override
  double get speed => c.value.playbackRate;
  @override
  void play() => c.play();
  @override
  void pause() => c.pause();
  @override
  void seekTo(Duration d) => c.seekTo(d);
  @override
  void setSpeed(double s) => c.setPlaybackRate(s);
}

/// `m:ss`, or `h:mm:ss` from an hour.
String formatVideoTime(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

const _skip = Duration(seconds: 10);
const _speeds = [1.0, 1.25, 1.5, 0.75];

/// Overlay controls drawn on top of the video: back 10 s / play-pause /
/// forward 10 s in the middle; time, a gold seek bar, speed and fullscreen at
/// the bottom. Tap shows/hides (auto-hides after 3 s while playing);
/// double-tap the right/left half skips ±10 s.
class VideoControls extends StatefulWidget {
  final VideoControlsAdapter player;
  final VoidCallback onFullscreen;

  /// Shows the «exit fullscreen» icon instead.
  final bool isFullscreen;

  const VideoControls({
    super.key,
    required this.player,
    required this.onFullscreen,
    this.isFullscreen = false,
  });

  @override
  State<VideoControls> createState() => _VideoControlsState();
}

class _VideoControlsState extends State<VideoControls> {
  bool _visible = true;
  Timer? _hide;
  double? _dragging; // seek bar value while the finger is on it
  Offset? _doubleTapAt;
  String? _flash; // «+10» / «-10» feedback after a double tap
  Timer? _flashTimer;

  VideoControlsAdapter get _p => widget.player;

  @override
  void initState() {
    super.initState();
    _p.addListener(_changed);
  }

  @override
  void didUpdateWidget(VideoControls old) {
    super.didUpdateWidget(old);
    if (old.player != widget.player) {
      old.player.removeListener(_changed);
      widget.player.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _p.removeListener(_changed);
    _hide?.cancel();
    _flashTimer?.cancel();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _show() {
    setState(() => _visible = true);
    _scheduleHide();
  }

  void _scheduleHide() {
    _hide?.cancel();
    if (!_p.isPlaying && !_willPlay) return;
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && _p.isPlaying && _dragging == null) {
        setState(() => _visible = false);
      }
    });
  }

  bool _willPlay = false;

  void _togglePlay() {
    if (_p.isPlaying) {
      _p.pause();
      _hide?.cancel();
      setState(() => _visible = true);
    } else {
      if (_p.duration > Duration.zero && _p.position >= _p.duration) {
        _p.seekTo(Duration.zero);
      }
      _willPlay = true;
      _p.play();
      _scheduleHide();
      _willPlay = false;
    }
  }

  void _skipBy(Duration d) {
    var to = _p.position + d;
    if (to < Duration.zero) to = Duration.zero;
    if (_p.duration > Duration.zero && to > _p.duration) to = _p.duration;
    _p.seekTo(to);
    _scheduleHide();
  }

  void _cycleSpeed() {
    final i = _speeds.indexWhere((s) => (s - _p.speed).abs() < 0.01);
    _p.setSpeed(_speeds[(i + 1) % _speeds.length]);
    _scheduleHide();
  }

  void _onDoubleTap(double width) {
    final at = _doubleTapAt;
    if (at == null) return;
    // In RTL the screen is still physical: right half = forward.
    final forward = at.dx > width / 2;
    _skipBy(forward ? _skip : -_skip);
    _flashTimer?.cancel();
    setState(() => _flash = forward ? '+10' : '-10');
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = _p.duration;
    final pos = _p.position > total && total > Duration.zero ? total : _p.position;
    final max = total.inMilliseconds <= 0 ? 1.0 : total.inMilliseconds.toDouble();
    final value = (_dragging ?? pos.inMilliseconds.toDouble()).clamp(0.0, max);

    return Directionality(
      // Media controls read left-to-right everywhere (YouTube does the same).
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              key: const Key('vc-surface'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _visible && _p.isPlaying
                  ? setState(() => _visible = false)
                  : _show(),
              onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
              onDoubleTap: () => _onDoubleTap(box.maxWidth),
            ),
            if (_p.isBuffering)
              const Center(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: CircularProgressIndicator(
                    color: Stitch.gold,
                    strokeWidth: 3,
                  ),
                ),
              ),
            if (_flash != null)
              Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$_flash ث',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            IgnorePointer(
              ignoring: !_visible,
              child: AnimatedOpacity(
                key: const Key('vc-layer'),
                opacity: _visible ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x33000000),
                              Color(0x22000000),
                              Color(0xAA000000),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _round(
                            const Key('vc-back'),
                            Icons.replay_10_rounded,
                            () => _skipBy(-_skip),
                          ),
                          const SizedBox(width: 22),
                          GestureDetector(
                            key: const Key('vc-play'),
                            onTap: _togglePlay,
                            child: Container(
                              width: 62,
                              height: 62,
                              decoration: const BoxDecoration(
                                color: Stitch.gold,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _p.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Stitch.ground,
                                size: 40,
                              ),
                            ),
                          ),
                          const SizedBox(width: 22),
                          _round(
                            const Key('vc-forward'),
                            Icons.forward_10_rounded,
                            () => _skipBy(_skip),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 4, 2),
                        child: Row(
                          children: [
                            Text(
                              formatVideoTime(
                                Duration(milliseconds: value.round()),
                              ),
                              style: _timeStyle,
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  activeTrackColor: Stitch.gold,
                                  inactiveTrackColor: Colors.white24,
                                  thumbColor: Stitch.gold,
                                  overlayColor:
                                      Stitch.gold.withValues(alpha: 0.2),
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 7,
                                  ),
                                ),
                                child: Slider(
                                  key: const Key('vc-seek'),
                                  min: 0,
                                  max: max,
                                  value: value,
                                  onChangeStart: (v) {
                                    _hide?.cancel();
                                    setState(() => _dragging = v);
                                  },
                                  onChanged: (v) =>
                                      setState(() => _dragging = v),
                                  onChangeEnd: (v) {
                                    _p.seekTo(Duration(milliseconds: v.round()));
                                    setState(() => _dragging = null);
                                    _scheduleHide();
                                  },
                                ),
                              ),
                            ),
                            Text(formatVideoTime(total), style: _timeStyle),
                            TextButton(
                              key: const Key('vc-speed'),
                              onPressed: _cycleSpeed,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                minimumSize: const Size(44, 36),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                              ),
                              child: Text(
                                '${_fmtSpeed(_p.speed)}x',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            IconButton(
                              key: const Key('vc-fullscreen'),
                              tooltip:
                                  widget.isFullscreen ? 'تصغير' : 'ملء الشاشة',
                              onPressed: widget.onFullscreen,
                              icon: Icon(
                                widget.isFullscreen
                                    ? Icons.fullscreen_exit_rounded
                                    : Icons.fullscreen_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _timeStyle = TextStyle(
    color: Colors.white,
    fontSize: 12,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static String _fmtSpeed(double s) =>
      s == s.roundToDouble() ? s.toStringAsFixed(0) : s.toString();

  Widget _round(Key key, IconData icon, VoidCallback onTap) => Material(
        color: Colors.black38,
        shape: const CircleBorder(),
        child: InkWell(
          key: key,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
        ),
      );
}
