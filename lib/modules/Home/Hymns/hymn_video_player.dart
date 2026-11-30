import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../stitch_widgets.dart';
import 'video_controls.dart';

/// Thumbnail of a YouTube link, or null when [url] isn't YouTube.
String? youTubeThumbnail(String url) {
  final id = YoutubePlayer.convertUrlToId(url);
  return (id == null || id.isEmpty)
      ? null
      : 'https://img.youtube.com/vi/$id/hqdefault.jpg';
}

/// Plays a video from EITHER a YouTube link or a direct file URL (e.g. a
/// Cloudinary upload) — used by hymns and weekly lessons.
///
/// Shows a poster (YouTube thumbnail, or a dark frame for uploaded files)
/// with a gold play button; the real player is only created on tap, so the
/// page opens fast and no data is used until the child presses play.
/// Both kinds use the same [VideoControls] overlay (play/pause, ±10 s,
/// seek bar, speed, fullscreen). Fullscreen is a landscape, edge-to-edge
/// page like YouTube's. YouTube links also get «افتح في يوتيوب».
class HymnVideoPlayer extends StatefulWidget {
  final String url;

  /// Replaces the real player (tests).
  final Widget Function(String url)? playerBuilder;

  const HymnVideoPlayer({super.key, required this.url, this.playerBuilder});

  @override
  State<HymnVideoPlayer> createState() => _HymnVideoPlayerState();
}

class _HymnVideoPlayerState extends State<HymnVideoPlayer> {
  bool _started = false;

  String? get _youTubeId {
    final id = YoutubePlayer.convertUrlToId(widget.url);
    return (id == null || id.isEmpty) ? null : id;
  }

  Future<void> _openInYouTube() async {
    final ok = await launchUrl(
      Uri.parse(widget.url),
      mode: LaunchMode.externalApplication,
    ).catchError((_) => false);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح يوتيوب')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final yt = _youTubeId;
    final Widget frame;
    if (!_started) {
      frame = _Poster(
        thumbnail: youTubeThumbnail(widget.url),
        onPlay: () => setState(() => _started = true),
      );
    } else if (widget.playerBuilder != null) {
      frame = widget.playerBuilder!(widget.url);
    } else if (yt != null) {
      frame = _YouTubeInline(id: yt);
    } else {
      frame = _FileInline(url: widget.url);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black,
              border: Border.all(color: Stitch.gold.withValues(alpha: 0.35)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: frame,
          ),
        ),
        if (yt != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: const Key('video-open-youtube'),
              onPressed: _openInYouTube,
              style: TextButton.styleFrom(foregroundColor: Stitch.inkMuted),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text(
                'افتح في يوتيوب',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }
}

/// Thumbnail + big gold play button.
class _Poster extends StatelessWidget {
  final String? thumbnail;
  final VoidCallback onPlay;
  const _Poster({required this.thumbnail, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      key: const Key('video-poster'),
      aspectRatio: 16 / 9,
      child: GestureDetector(
        onTap: onPlay,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (thumbnail != null)
              Image.network(
                thumbnail!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const _DarkFrame(),
              )
            else
              const _DarkFrame(),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x11000000), Color(0x99000000)],
                ),
              ),
            ),
            Center(
              child: Container(
                key: const Key('video-play'),
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: Stitch.gold,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Stitch.gold.withValues(alpha: 0.45),
                      blurRadius: 18,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Stitch.ground,
                  size: 44,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DarkFrame extends StatelessWidget {
  const _DarkFrame();
  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF004D56), Color(0xFF001F26)],
          ),
        ),
        child: Center(
          child: Icon(Icons.movie_rounded, color: Colors.white24, size: 56),
        ),
      );
}

/// Locks landscape + hides the system bars while a fullscreen page is open.
void _enterFullscreen() {
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
}

void _exitFullscreen() {
  SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
}

/// Black page that fills the screen with [video] (kept at [aspectRatio],
/// as large as fits — like YouTube) and our controls on top.
class _FullscreenShell extends StatelessWidget {
  final Widget video;
  final double aspectRatio;
  final VideoControlsAdapter player;
  final VoidCallback onExit;
  const _FullscreenShell({
    required this.video,
    required this.aspectRatio,
    required this.player,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: AspectRatio(aspectRatio: aspectRatio, child: video),
            ),
            VideoControls(player: player, onFullscreen: onExit, isFullscreen: true),
          ],
        ),
      );
}

/// Inline YouTube player (starts playing) with our controls.
class _YouTubeInline extends StatefulWidget {
  final String id;
  const _YouTubeInline({required this.id});
  @override
  State<_YouTubeInline> createState() => _YouTubeInlineState();
}

class _YouTubeInlineState extends State<_YouTubeInline> {
  late final YoutubePlayerController _c = YoutubePlayerController(
    initialVideoId: widget.id,
    flags: const YoutubePlayerFlags(
      autoPlay: true,
      enableCaption: true,
      hideControls: true,
      hideThumbnail: true,
    ),
  );
  late final YouTubeAdapter _a = YouTubeAdapter(_c);

  Future<void> _fullscreen() async {
    final at = _c.value.position;
    final wasPlaying = _c.value.isPlaying;
    _c.pause();
    final back = await Navigator.of(context).push<Duration>(
      MaterialPageRoute(
        builder: (_) => _YouTubeFullscreenPage(
          id: widget.id,
          startAt: at,
          autoPlay: wasPlaying,
        ),
      ),
    );
    if (!mounted) return;
    if (back != null) _c.seekTo(back);
    if (wasPlaying) _c.play();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            YoutubePlayer(controller: _c, showVideoProgressIndicator: false),
            VideoControls(player: _a, onFullscreen: _fullscreen),
          ],
        ),
      );
}

/// Fullscreen YouTube (its webview can't move between pages, so this page
/// has its own player that starts where the inline one stopped); pops back
/// with the position.
class _YouTubeFullscreenPage extends StatefulWidget {
  final String id;
  final Duration startAt;
  final bool autoPlay;
  const _YouTubeFullscreenPage({
    required this.id,
    required this.startAt,
    required this.autoPlay,
  });
  @override
  State<_YouTubeFullscreenPage> createState() => _YouTubeFullscreenPageState();
}

class _YouTubeFullscreenPageState extends State<_YouTubeFullscreenPage> {
  late final YoutubePlayerController _c = YoutubePlayerController(
    initialVideoId: widget.id,
    flags: YoutubePlayerFlags(
      autoPlay: widget.autoPlay,
      enableCaption: true,
      hideControls: true,
      hideThumbnail: true,
      startAt: widget.startAt.inSeconds,
    ),
  );
  late final YouTubeAdapter _a = YouTubeAdapter(_c);

  @override
  void initState() {
    super.initState();
    _enterFullscreen();
  }

  @override
  void dispose() {
    _exitFullscreen();
    _c.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop(_c.value.position);

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _close();
        },
        child: _FullscreenShell(
          video: YoutubePlayer(controller: _c, showVideoProgressIndicator: false),
          aspectRatio: 16 / 9,
          player: _a,
          onExit: _close,
        ),
      );
}

/// Inline player for an uploaded video file (starts playing).
class _FileInline extends StatefulWidget {
  final String url;
  const _FileInline({required this.url});
  @override
  State<_FileInline> createState() => _FileInlineState();
}

class _FileInlineState extends State<_FileInline> {
  VideoPlayerController? _video;
  VideoPlayerAdapter? _a;
  bool _ready = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final v = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _video = v;
    _a = VideoPlayerAdapter(v);
    v.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      v.play();
    }).catchError((_) {
      if (mounted) setState(() => _error = true);
    });
  }

  void _retry() {
    _video?.dispose();
    setState(() {
      _ready = false;
      _error = false;
    });
    _load();
  }

  /// Same controller on a fullscreen page — playback just continues.
  Future<void> _fullscreen() async {
    final v = _video;
    if (v == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => _FileFullscreenPage(video: v)),
    );
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  double get _ratio {
    final r = _video?.value.aspectRatio ?? 0;
    return r == 0 ? 16 / 9 : r;
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off_rounded, color: Colors.white54, size: 36),
            const SizedBox(height: 8),
            const Text(
              'تعذّر تشغيل الفيديو',
              style: TextStyle(color: Colors.white70),
            ),
            TextButton.icon(
              onPressed: _retry,
              style: TextButton.styleFrom(foregroundColor: Stitch.gold),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('حاول تاني'),
            ),
          ],
        ),
      );
    }
    if (!_ready || _video == null) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: CircularProgressIndicator(color: Stitch.gold)),
      );
    }
    return AspectRatio(
      aspectRatio: _ratio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          VideoPlayer(_video!),
          VideoControls(player: _a!, onFullscreen: _fullscreen),
        ],
      ),
    );
  }
}

class _FileFullscreenPage extends StatefulWidget {
  final VideoPlayerController video;
  const _FileFullscreenPage({required this.video});
  @override
  State<_FileFullscreenPage> createState() => _FileFullscreenPageState();
}

class _FileFullscreenPageState extends State<_FileFullscreenPage> {
  late final VideoPlayerAdapter _a = VideoPlayerAdapter(widget.video);

  @override
  void initState() {
    super.initState();
    _enterFullscreen();
  }

  @override
  void dispose() {
    _exitFullscreen();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.video.value.aspectRatio;
    return _FullscreenShell(
      video: VideoPlayer(widget.video),
      aspectRatio: r == 0 ? 16 / 9 : r,
      player: _a,
      onExit: () => Navigator.of(context).pop(),
    );
  }
}
