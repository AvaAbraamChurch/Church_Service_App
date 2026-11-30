import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../core/models/hymn_model.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/hymn_download_service.dart';
import '../stitch_widgets.dart';

String formatHymnTime(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
}

/// Next speed in the 0.75 → 1.0 → 1.25 cycle.
double nextHymnRate(double r) => r < 0.9 ? 1.0 : (r < 1.1 ? 1.25 : 0.75);

/// Stitch `_12` player: progress, ±10 s, play/pause, speed, repeat and the
/// offline download toggle.
class HymnPlayerBar extends StatefulWidget {
  final HymnModel hymn;
  final AudioPlayerService player;
  final HymnDownloadService downloads;

  const HymnPlayerBar({
    super.key,
    required this.hymn,
    required this.player,
    required this.downloads,
  });

  @override
  State<HymnPlayerBar> createState() => _HymnPlayerBarState();
}

class _HymnPlayerBarState extends State<HymnPlayerBar> {
  bool _downloaded = false;
  bool _downloading = false;
  double _progress = 0;

  String get _url => widget.hymn.audioUrl ?? '';
  AudioPlayerService get _p => widget.player;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant HymnPlayerBar old) {
    super.didUpdateWidget(old);
    if (old.hymn.id != widget.hymn.id) _refresh();
  }

  Future<void> _refresh() async {
    if (_url.isEmpty) return;
    final d = await widget.downloads.isDownloaded(widget.hymn.id, _url);
    if (mounted) setState(() => _downloaded = d);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _togglePlay() async {
    try {
      if (_p.isCurrentAudio(_url) && _p.isPlaying) {
        await _p.pause();
      } else if (_p.isCurrentAudio(_url) && _p.isPaused) {
        await _p.resume();
      } else {
        final local = await widget.downloads.localPathIfDownloaded(
          widget.hymn.id,
          _url,
        );
        await _p.play(_url, filePath: local);
      }
    } catch (e) {
      _snack('خطأ في تشغيل الصوت');
    }
  }

  Future<void> _download() async {
    if (_downloading) return;
    if (_downloaded) {
      await widget.downloads.delete(widget.hymn.id, _url);
      if (mounted) setState(() => _downloaded = false);
      _snack('تم حذف اللحن المحمّل');
      return;
    }
    setState(() {
      _downloading = true;
      _progress = 0;
    });
    try {
      await widget.downloads.download(
        widget.hymn.id,
        _url,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (mounted) {
        setState(() {
          _downloaded = true;
          _downloading = false;
        });
      }
      _snack('تم تحميل اللحن للاستماع بدون إنترنت');
    } catch (_) {
      if (mounted) setState(() => _downloading = false);
      _snack('فشل تحميل اللحن');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_url.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('hymn-player'),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: const Color(0xF2001A20),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 18)],
      ),
      child: ValueListenableBuilder<PlayerState>(
        valueListenable: _p.playerStateNotifier,
        builder: (context, _, __) {
          final current = _p.isCurrentAudio(_url);
          final playing = current && _p.isPlaying;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ValueListenableBuilder<Duration>(
                valueListenable: _p.positionNotifier,
                builder: (context, pos, __) => ValueListenableBuilder<Duration>(
                  valueListenable: _p.durationNotifier,
                  builder: (context, dur, __) {
                    final p = current ? pos : Duration.zero;
                    final d = current ? dur : Duration.zero;
                    final max = d.inMilliseconds <= 0
                        ? 1.0
                        : d.inMilliseconds.toDouble();
                    return Column(
                      children: [
                        SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 3,
                            activeTrackColor: Stitch.gold,
                            inactiveTrackColor: Colors.white12,
                            thumbColor: Stitch.gold,
                            overlayShape: SliderComponentShape.noOverlay,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                            ),
                          ),
                          child: Slider(
                            value: p.inMilliseconds
                                .clamp(0, max.toInt())
                                .toDouble(),
                            max: max,
                            onChanged: current
                                ? (v) =>
                                      _p.seek(Duration(milliseconds: v.round()))
                                : null,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            children: [
                              Text(
                                formatHymnTime(p),
                                style: const TextStyle(
                                  color: Stitch.inkMuted,
                                  fontSize: 11,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                formatHymnTime(d),
                                style: const TextStyle(
                                  color: Stitch.inkMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: _p.rateNotifier,
                    builder: (context, rate, __) => TextButton(
                      key: const Key('hymn-speed'),
                      style: TextButton.styleFrom(
                        foregroundColor: Stitch.aqua,
                        minimumSize: const Size(48, 36),
                      ),
                      onPressed: () => _p.setRate(nextHymnRate(rate)),
                      child: Text('${rate}x'),
                    ),
                  ),
                  IconButton(
                    key: const Key('hymn-back10'),
                    onPressed: current
                        ? () => _p.skip(const Duration(seconds: -10))
                        : null,
                    icon: const Icon(Icons.replay_10_rounded),
                    color: Colors.white,
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: _p.isLoadingNotifier,
                    builder: (context, loading, __) => Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFFF1BE66), Color(0xFFB97C3A)],
                        ),
                      ),
                      child: loading
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Stitch.ground,
                              ),
                            )
                          : IconButton(
                              key: const Key('hymn-play'),
                              onPressed: _togglePlay,
                              icon: Icon(
                                playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Stitch.ground,
                                size: 32,
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    key: const Key('hymn-fwd10'),
                    onPressed: current
                        ? () => _p.skip(const Duration(seconds: 10))
                        : null,
                    icon: const Icon(Icons.forward_10_rounded),
                    color: Colors.white,
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: _p.loopNotifier,
                    builder: (context, loop, __) => IconButton(
                      key: const Key('hymn-loop'),
                      tooltip: 'تكرار اللحن',
                      onPressed: () => _p.setLoop(!loop),
                      icon: Icon(
                        Icons.repeat_one_rounded,
                        color: loop ? Stitch.gold : Stitch.inkMuted,
                      ),
                    ),
                  ),
                  _downloading
                      ? SizedBox(
                          width: 40,
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value: _progress > 0 ? _progress : null,
                                color: Stitch.aqua,
                              ),
                            ),
                          ),
                        )
                      : IconButton(
                          key: const Key('hymn-download'),
                          tooltip: _downloaded
                              ? 'حذف التحميل'
                              : 'تحميل للاستماع بدون إنترنت',
                          onPressed: _download,
                          icon: Icon(
                            _downloaded
                                ? Icons.download_done_rounded
                                : Icons.download_rounded,
                            color: _downloaded ? Stitch.mint : Colors.white,
                          ),
                        ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
