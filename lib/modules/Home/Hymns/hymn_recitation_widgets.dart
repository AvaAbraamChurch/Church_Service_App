import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../core/models/family_scope.dart';
import '../../../core/models/hymn_model.dart';
import '../../../core/models/hymn_recitation.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/hymn_recitation_repository.dart';
import '../../../core/services/cloudinary_upload_service.dart';
import '../stitch_widgets.dart';

/// Microphone access, behind an interface so screens can be tested.
abstract class RecitationRecorder {
  Future<bool> hasPermission();
  Future<void> start();

  /// Returns the recorded file path, or null if nothing was captured.
  Future<String?> stop();
  Future<void> cancel();
  void dispose() {}
}

/// Real recorder (package:record), AAC in an .m4a temp file.
class DeviceRecitationRecorder implements RecitationRecorder {
  final AudioRecorder _rec = AudioRecorder();

  @override
  Future<bool> hasPermission() => _rec.hasPermission();

  @override
  Future<void> start() async {
    if (kIsWeb) {
      // Browsers have no temp folder: record to an in-memory blob (webm/opus,
      // what browsers can encode); stop() returns its blob: URL.
      await _rec.start(
        const RecordConfig(encoder: AudioEncoder.opus, numChannels: 1),
        path: '',
      );
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/recitation_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(
      const RecordConfig(bitRate: 64000, numChannels: 1),
      path: path,
    );
  }

  @override
  Future<String?> stop() => _rec.stop();

  @override
  Future<void> cancel() => _rec.cancel();

  @override
  void dispose() => _rec.dispose();
}

typedef RecitationUploader =
    Future<String> Function(String filePath, String childId);

Future<String> _defaultUpload(String path, String childId) async {
  if (kIsWeb) {
    // [path] is the recording's blob: URL — read its bytes over http.
    final res = await http.get(Uri.parse(path));
    if (res.statusCode != 200) {
      throw Exception('Could not read the recording (${res.statusCode})');
    }
    return CloudinaryUploadService().uploadHymnRecitationBytes(
      res.bodyBytes,
      childId,
    );
  }
  return CloudinaryUploadService().uploadHymnRecitation(File(path), childId);
}

/// «سجّل صوتك للمُعلم» — shown inside a hymn for children. Records, lets the
/// child listen back, then sends it to their family servant for review.
class HymnRecitationCard extends StatefulWidget {
  final UserModel child;
  final HymnModel hymn;
  final HymnRecitationRepository? repository;
  final RecitationRecorder? recorder;
  final RecitationUploader? upload;

  const HymnRecitationCard({
    super.key,
    required this.child,
    required this.hymn,
    this.repository,
    this.recorder,
    this.upload,
  });

  @override
  State<HymnRecitationCard> createState() => _HymnRecitationCardState();
}

enum _Phase { idle, recording, recorded, sending }

class _HymnRecitationCardState extends State<HymnRecitationCard> {
  late final HymnRecitationRepository _repo =
      widget.repository ?? HymnRecitationRepository();
  late final RecitationRecorder _rec =
      widget.recorder ?? DeviceRecitationRecorder();
  late final Stream<Map<String, HymnRecitation>> _mine = _repo.watchMine(
    widget.child.id,
  );

  _Phase _phase = _Phase.idle;
  String? _path;
  int _seconds = 0;
  Timer? _ticker;
  AudioPlayer? _preview;

  @override
  void dispose() {
    _ticker?.cancel();
    if (_phase == _Phase.recording) _rec.cancel();
    _rec.dispose();
    _preview?.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _start() async {
    if (!await _rec.hasPermission()) {
      _snack('محتاجين إذن الميكروفون عشان تسجّل');
      return;
    }
    try {
      await _rec.start();
    } catch (e) {
      debugPrint('HymnRecitationCard: start failed: $e');
      _snack('تعذّر بدء التسجيل');
      return;
    }
    _seconds = 0;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
      if (_seconds >= 300) _stop(); // 5-minute cap
    });
    setState(() => _phase = _Phase.recording);
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    final p = await _rec.stop();
    if (!mounted) return;
    setState(() {
      _path = p;
      _phase = p == null ? _Phase.idle : _Phase.recorded;
    });
  }

  Future<void> _discard() async {
    await _preview?.stop();
    setState(() {
      _path = null;
      _phase = _Phase.idle;
    });
  }

  Future<void> _listen() async {
    final p = _path;
    if (p == null) return;
    _preview ??= AudioPlayer();
    await _preview!.play(kIsWeb ? UrlSource(p) : DeviceFileSource(p));
  }

  Future<void> _send() async {
    final p = _path;
    if (p == null) return;
    setState(() => _phase = _Phase.sending);
    try {
      final url = await (widget.upload ?? _defaultUpload)(p, widget.child.id);
      await _repo.submit(
        child: widget.child,
        hymn: widget.hymn,
        audioUrl: url,
        durationSec: _seconds,
      );
      if (!mounted) return;
      setState(() {
        _path = null;
        _phase = _Phase.idle;
      });
      _snack('اتبعت التسجيل لخادم الفصل 🎙️');
    } on HymnRecitationException catch (e) {
      _snack(e.messageAr);
      if (mounted) setState(() => _phase = _Phase.recorded);
    } catch (e, st) {
      debugPrint('HymnRecitationCard: send failed: $e\n$st');
      _snack('تعذّر الإرسال، تأكد من الإنترنت وجرّب تاني');
      if (mounted) setState(() => _phase = _Phase.recorded);
    }
  }

  String get _clock =>
      '${(_seconds ~/ 60).toString().padLeft(2, '0')}:${(_seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, HymnRecitation>>(
      stream: _mine,
      builder: (context, snap) {
        final r = snap.data?[widget.hymn.id];
        return StitchCard(
          key: const Key('hymn-recitation-card'),
          highlighted: r?.isApproved ?? false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Stitch.gold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.mic_rounded, color: Stitch.gold),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'سجّل صوتك للمُعلم',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          'سمّع اللحن وابعته لخادم الفصل يعتمده',
                          style: TextStyle(
                            color: Stitch.inkMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (r != null) _statusPill(r),
                ],
              ),
              if (r != null && r.needsRetry && r.servantNote.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('hymn-recitation-note'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF8A3D).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'ملاحظة الخادم: ${r.servantNote}',
                    style: const TextStyle(color: Stitch.ink, fontSize: 13),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (r?.isApproved ?? false)
                const Text(
                  'برافو! اللحن ده اتعتمد ✓',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Stitch.gold,
                    fontWeight: FontWeight.bold,
                  ),
                )
              else
                _controls(),
            ],
          ),
        );
      },
    );
  }

  Widget _statusPill(HymnRecitation r) => r.isApproved
      ? const StitchPill('تم الحفظ', color: Stitch.gold, icon: Icons.check)
      : r.isPending
      ? const StitchPill(
          'في انتظار الخادم',
          color: Stitch.aqua,
          icon: Icons.hourglass_top_rounded,
        )
      : const StitchPill(
          'جرّب تاني',
          color: Color(0xFFFF8A3D),
          icon: Icons.refresh,
        );

  Widget _controls() {
    switch (_phase) {
      case _Phase.idle:
        return StitchButton(
          key: const Key('hymn-record-start'),
          label: 'ابدأ التسميع 🎙️',
          gold: true,
          onPressed: _start,
        );
      case _Phase.recording:
        return Row(
          children: [
            const Icon(
              Icons.fiber_manual_record,
              color: Color(0xFFE63946),
              size: 18,
            ),
            const SizedBox(width: 6),
            Text(
              _clock,
              key: const Key('hymn-record-clock'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            FilledButton.icon(
              key: const Key('hymn-record-stop'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE63946),
                foregroundColor: Colors.white,
              ),
              onPressed: _stop,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('إيقاف'),
            ),
          ],
        );
      case _Phase.recorded:
      case _Phase.sending:
        final sending = _phase == _Phase.sending;
        return Row(
          children: [
            IconButton(
              key: const Key('hymn-record-listen'),
              tooltip: 'اسمع تسجيلك',
              onPressed: sending ? null : _listen,
              icon: const Icon(Icons.play_circle_fill, color: Stitch.aqua),
              iconSize: 36,
            ),
            IconButton(
              key: const Key('hymn-record-discard'),
              tooltip: 'سجّل من جديد',
              onPressed: sending ? null : _discard,
              icon: const Icon(Icons.delete_outline, color: Stitch.inkMuted),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StitchButton(
                key: const Key('hymn-record-send'),
                label: sending ? 'جاري الإرسال…' : 'ابعت للخادم',
                icon: Icons.send_rounded,
                onPressed: sending ? null : _send,
              ),
            ),
          ],
        );
    }
  }
}

/// «حفظت X من Y لحناً» header for the hymn library (children).
class HymnProgressHeader extends StatelessWidget {
  final int approved;
  final int total;
  final int pending;
  const HymnProgressHeader({
    super.key,
    required this.approved,
    required this.total,
    required this.pending,
  });

  @override
  Widget build(BuildContext context) => StitchCard(
    key: const Key('hymn-progress'),
    highlighted: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.workspace_premium_rounded, color: Stitch.gold),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'بطل التسبيح المرتل',
                style: TextStyle(
                  color: Stitch.gold,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (pending > 0)
              StitchPill(
                '$pending في انتظار الخادم',
                color: Stitch.aqua,
                icon: Icons.hourglass_top_rounded,
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'حفظت $approved من $total لحناً',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        StitchProgress(
          value: total == 0 ? 0 : approved / total,
          trailing: total == 0 ? null : '${(approved * 100 / total).round()}%',
          color: Stitch.gold,
        ),
      ],
    ),
  );
}

/// Staff screen: listen to pending recitations of the family and approve or
/// ask for another try.
class HymnRecitationsReviewScreen extends StatefulWidget {
  final UserModel reviewer;
  final HymnRecitationRepository? repository;
  final bool playAudio;

  const HymnRecitationsReviewScreen({
    super.key,
    required this.reviewer,
    this.repository,
    this.playAudio = true,
  });

  @override
  State<HymnRecitationsReviewScreen> createState() =>
      _HymnRecitationsReviewScreenState();
}

class _HymnRecitationsReviewScreenState
    extends State<HymnRecitationsReviewScreen> {
  late final HymnRecitationRepository _repo =
      widget.repository ?? HymnRecitationRepository();
  late final FamilyScope? _scope = FamilyScope.restrictionFor(widget.reviewer);
  late final Stream<List<HymnRecitation>> _pending = _repo.watchPending(
    scope: _scope,
  );
  late final Stream<List<HymnRecitation>> _reviewed = _repo.watchReviewed(
    scope: _scope,
  );
  int _tab = 0;
  AudioPlayer? _player;
  String? _playing;
  final Set<String> _busy = {};

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _play(HymnRecitation r) async {
    if (!widget.playAudio) {
      setState(() => _playing = r.id);
      return;
    }
    _player ??= AudioPlayer();
    if (_playing == r.id) {
      await _player!.stop();
      setState(() => _playing = null);
      return;
    }
    await _player!.play(UrlSource(r.audioUrl));
    setState(() => _playing = r.id);
  }

  Future<void> _decide(HymnRecitation r, bool approve) async {
    var note = '';
    if (!approve) {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('ملاحظة للطفل'),
            content: TextField(
              key: const Key('recitation-note'),
              controller: c,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'مثلاً: ركّز على الهزات في الجملة التانية',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                key: const Key('recitation-note-send'),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('ابعت'),
              ),
            ],
          ),
        ),
      );
      note = c.text;
      if (ok != true) return;
    }
    setState(() => _busy.add(r.id));
    try {
      await _repo.review(
        recitationId: r.id,
        approve: approve,
        reviewerId: widget.reviewer.id,
        note: note,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذّر الحفظ، جرّب تاني')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StitchScaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xCC00222A),
          foregroundColor: Colors.white,
          title: const Text(
            'تسميعات الألحان',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: StreamBuilder<List<HymnRecitation>>(
          stream: _pending,
          builder: (context, ps) => StreamBuilder<List<HymnRecitation>>(
            stream: _reviewed,
            builder: (context, rs) {
              if (ps.hasError || rs.hasError) {
                return _empty(
                  Icons.cloud_off_rounded,
                  'تعذّر تحميل التسميعات',
                  'تأكد من الإنترنت، ولو المشكلة مستمرة يبقى قواعد Firestore الجديدة لسه متنشرتش.',
                );
              }
              if (!ps.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final pending = ps.data!;
              final reviewed = rs.data ?? const <HymnRecitation>[];
              final approved = reviewed.where((r) => r.isApproved).length;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _summary(
                    pending.length,
                    approved,
                    reviewed.length - approved,
                  ),
                  const SizedBox(height: 12),
                  _tabs(pending.length, reviewed.length),
                  const SizedBox(height: 12),
                  if (_tab == 0) ...[
                    if (pending.isEmpty)
                      _empty(
                        Icons.mic_none_rounded,
                        'مفيش تسميعات مستنية مراجعة 👌',
                        'لما طفل من الأسرة يفتح لحن ويضغط «ابدأ التسميع» ويبعت تسجيله، هيظهر هنا تسمعه وتعتمده.',
                      )
                    else
                      for (final r in pending) _tile(r),
                  ] else ...[
                    if (reviewed.isEmpty)
                      _empty(
                        Icons.history_rounded,
                        'لسه ما راجعتش تسميعات',
                        'التسميعات اللي تعتمدها أو ترجّعها للتدريب هتظهر هنا.',
                      )
                    else
                      for (final r in reviewed) _reviewedTile(r),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _summary(int pending, int approved, int retry) => StitchCard(
    key: const Key('recitation-summary'),
    highlighted: pending > 0,
    child: Row(
      children: [
        _stat('$pending', 'مستنية', Stitch.aqua),
        _stat('$approved', 'معتمدة', Stitch.gold),
        _stat('$retry', 'تحتاج تدريب', const Color(0xFFFF8A3D)),
      ],
    ),
  );

  Widget _stat(String n, String label, Color c) => Expanded(
    child: Column(
      children: [
        Text(
          n,
          style: TextStyle(color: c, fontSize: 24, fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
        ),
      ],
    ),
  );

  Widget _tabs(int pending, int reviewed) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Stitch.card,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        for (final (i, label) in [
          (0, 'مستنية ($pending)'),
          (1, 'اتراجعت ($reviewed)'),
        ])
          Expanded(
            child: GestureDetector(
              key: Key('recitation-tab-$i'),
              onTap: () => setState(() => _tab = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _tab == i
                      ? Stitch.gold.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: _tab == i
                      ? Border.all(color: Stitch.gold.withValues(alpha: 0.6))
                      : null,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: _tab == i ? Stitch.gold : Stitch.inkMuted,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _empty(IconData icon, String title, String body) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: Stitch.teal.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Stitch.aqua, size: 36),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Stitch.inkMuted, height: 1.6),
        ),
      ],
    ),
  );

  Widget _reviewedTile(HymnRecitation r) => StitchCard(
    key: Key('recitation-done-${r.id}'),
    padding: const EdgeInsets.all(12),
    child: Row(
      children: [
        IconButton(
          onPressed: () => _play(r),
          icon: Icon(
            _playing == r.id
                ? Icons.stop_circle_rounded
                : Icons.play_circle_outline_rounded,
            color: Stitch.aqua,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.childName,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'لحن ${r.hymnTitle}'
                '${r.servantNote.isEmpty ? '' : ' • ${r.servantNote}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        r.isApproved
            ? const StitchPill('معتمد', color: Stitch.gold, icon: Icons.check)
            : const StitchPill(
                'تدريب',
                color: Color(0xFFFF8A3D),
                icon: Icons.refresh,
              ),
      ],
    ),
  );

  Widget _tile(HymnRecitation r) {
    final busy = _busy.contains(r.id);
    final playing = _playing == r.id;
    return StitchCard(
      key: Key('recitation-${r.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: Key('recitation-play-${r.id}'),
                iconSize: 40,
                onPressed: () => _play(r),
                icon: Icon(
                  playing
                      ? Icons.stop_circle_rounded
                      : Icons.play_circle_fill_rounded,
                  color: Stitch.aqua,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.childName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'لحن ${r.hymnTitle} • ${r.durationSec ~/ 60}:${(r.durationSec % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: Stitch.inkMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: Key('recitation-retry-${r.id}'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF8A3D),
                    side: const BorderSide(color: Color(0xFFFF8A3D)),
                  ),
                  onPressed: busy ? null : () => _decide(r, false),
                  child: const Text('يحتاج تدريب'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: Key('recitation-approve-${r.id}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Stitch.gold,
                    foregroundColor: Stitch.ground,
                  ),
                  onPressed: busy ? null : () => _decide(r, true),
                  child: const Text('اعتماد ✓'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
