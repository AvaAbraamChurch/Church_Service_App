import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/models/nogm/nogm_models.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/nogm_quiz_repository.dart';
import '../../../core/styles/colors.dart';
import 'nogm_style.dart';

enum _Phase { intro, starting, running, submitting, result, failed }

/// The weekly competition: «ابدأ» asks the server to start the clock, then
/// the child answers against a countdown measured from the server's deadline
/// (never the device clock) and the answers are sent automatically at zero.
class NogmQuizTakeScreen extends StatefulWidget {
  final UserModel user;
  final NogmQuizModel quiz;
  final NogmQuizRepository? repository;

  const NogmQuizTakeScreen({
    super.key,
    required this.user,
    required this.quiz,
    this.repository,
  });

  @override
  State<NogmQuizTakeScreen> createState() => _NogmQuizTakeScreenState();
}

class _NogmQuizTakeScreenState extends State<NogmQuizTakeScreen>
    with WidgetsBindingObserver {
  late final NogmQuizRepository _repo =
      widget.repository ?? NogmQuizRepository();
  _Phase _phase = _Phase.intro;
  late final List<String> _answers = List.filled(
    widget.quiz.questions.length,
    '',
  );
  int _remainingMs = 0;
  Timer? _timer;
  NogmQuizResult? _result;
  String? _error;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  /// The ticking timer pauses while the app is in the background, so on
  /// return re-read the remaining time from the server (start is idempotent).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _phase == _Phase.running) {
      _repo
          .start(widget.quiz.id)
          .then((s) {
            if (mounted && _phase == _Phase.running) {
              setState(() => _remainingMs = s.remaining.inMilliseconds);
            }
          })
          .catchError((_) {});
    }
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.starting;
      _error = null;
    });
    try {
      final s = await _repo.start(widget.quiz.id);
      if (!mounted) return;
      _remainingMs = s.remaining.inMilliseconds;
      setState(() => _phase = _Phase.running);
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _phase != _Phase.running) return;
        setState(() => _remainingMs -= 1000);
        if (_remainingMs <= 0) _submit(auto: true);
      });
      if (_remainingMs <= 0) _submit(auto: true);
    } on NogmQuizException catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.intro;
          _error = e.messageAr;
        });
      }
    }
  }

  Future<void> _submit({bool auto = false}) async {
    if (_sent) return;
    _sent = true;
    _timer?.cancel();
    setState(() => _phase = _Phase.submitting);
    try {
      final r = await _repo.submit(widget.quiz.id, List.of(_answers));
      if (!mounted) return;
      setState(() {
        _result = r;
        _phase = _Phase.result;
      });
    } on NogmQuizException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.messageAr;
        _phase = _Phase.failed;
      });
    }
  }

  String get _clock {
    final secs = (_remainingMs <= 0 ? 0 : (_remainingMs / 1000).ceil());
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return NogmScaffold(
      plated: true,
      title: widget.quiz.title,
      body: switch (_phase) {
        _Phase.intro || _Phase.starting => _intro(),
        _Phase.running => _questions(),
        _Phase.submitting => const Center(child: CircularProgressIndicator()),
        _Phase.result => _resultView(),
        _Phase.failed => _failed(),
      },
    );
  }

  Text _t(String s, {double size = 14, Color? color, bool bold = false}) =>
      Text(
        s,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: size,
          color: color ?? AppColors.textOnDark,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      );

  Widget _intro() {
    final q = widget.quiz;
    return StreamBuilder<NogmQuizAttempt?>(
      stream: _repo.watchMyAttempt(q.id, widget.user.id),
      builder: (context, snap) {
        final done = snap.data;
        if (done != null && done.submitted && _phase == _Phase.intro) {
          return Center(
            key: const Key('nogm-already'),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle,
                    color: AppColors.success,
                    size: 64,
                  ),
                  const SizedBox(height: 12),
                  _t('حليت المسابقة دي قبل كده', size: 18, bold: true),
                  const SizedBox(height: 8),
                  _t(
                    '${done.correctCount} من ${done.total} — ${done.starsAwarded} نجمة · ${done.couponsAwarded} كوبون',
                  ),
                  if (done.firstSolver) ...[
                    const SizedBox(height: 8),
                    _t('كنت الأول! 🌟', color: AppColors.accent, bold: true),
                  ],
                ],
              ),
            ),
          );
        }
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.timer_outlined,
                  color: AppColors.accent,
                  size: 64,
                ),
                const SizedBox(height: 12),
                _t(q.title, size: 20, bold: true),
                const SizedBox(height: 8),
                _t('${q.questions.length} سؤال — عندك ${q.durationSec} ثانية'),
                const SizedBox(height: 4),
                _t(
                  'أول واحد يحل كل الأسئلة صح بياخد بونص ${q.firstBonusPercent}% 🌟',
                  color: AppColors.textOnDarkMuted,
                ),
                const SizedBox(height: 4),
                _t(
                  'بمجرد ما تدوس «ابدأ» الوقت بيتحسب ومينفعش توقفه',
                  color: AppColors.warning,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _t(_error!, color: AppColors.danger, bold: true),
                ],
                const SizedBox(height: 20),
                NogmGradientButton(
                  key: const Key('nogm-start'),
                  onPressed: _phase == _Phase.starting ? null : _start,
                  icon: Icons.play_arrow_rounded,
                  label: _phase == _Phase.starting ? 'ثانية…' : 'ابدأ',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _questions() {
    final q = widget.quiz;
    final low = _remainingMs <= 10000;
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: low ? AppColors.danger : AppColors.surface,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.timer, color: AppColors.textOnDark),
              const SizedBox(width: 8),
              Text(
                _clock,
                key: const Key('nogm-timer'),
                style: const TextStyle(
                  color: AppColors.textOnDark,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (var i = 0; i < q.questions.length; i++) _question(i),
              const SizedBox(height: 8),
              NogmGradientButton(
                key: const Key('nogm-submit'),
                onPressed: () => _submit(),
                icon: Icons.check_rounded,
                label: 'إرسال الإجابات',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _question(int i) {
    final q = widget.quiz.questions[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${i + 1}. ${q.text}',
              style: const TextStyle(
                color: AppColors.textOnDark,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            for (var o = 0; o < q.options.length; o++)
              InkWell(
                key: Key('nogm-option-$i-$o'),
                onTap: () => setState(() => _answers[i] = '$o'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        _answers[i] == '$o'
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: _answers[i] == '$o'
                            ? AppColors.accent
                            : AppColors.textOnDarkMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          q.options[o],
                          style: const TextStyle(color: AppColors.textOnDark),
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

  Widget _resultView() {
    final r = _result!;
    return ListView(
      key: const Key('nogm-result'),
      padding: const EdgeInsets.all(24),
      children: [
        if (r.firstSolver)
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.2),
              border: Border.all(color: AppColors.accent, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: _t(
              'أنت الأول! 🌟',
              size: 26,
              color: AppColors.accent,
              bold: true,
            ),
          ),
        NogmSection(
          icon: Icons.fact_check_rounded,
          title: 'علامتك: ${r.correctCount} من ${r.total}',
          subtitle: r.total == 0
              ? null
              : '${(100 * r.correctCount / r.total).round()}٪',
          children: [
            Row(
              children: [
                Expanded(
                  child: _stat(
                    Icons.star_rounded,
                    '+${r.starsAwarded} نجمة',
                    nogmGold,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _stat(
                    Icons.confirmation_number_rounded,
                    '+${r.couponsAwarded} كوبون',
                    nogmTeal,
                  ),
                ),
              ],
            ),
            if (r.starReached) ...[
              const SizedBox(height: 12),
              _t(
                'وصلت لنجم الميلاد! 🎉',
                size: 20,
                color: AppColors.accent,
                bold: true,
              ),
            ],
          ],
        ),
        NogmSection(
          icon: Icons.rate_review_rounded,
          title: 'مراجعة الأسئلة والإجابات',
          children: [
            for (var i = 0; i < widget.quiz.questions.length; i++)
              _review(i, r),
          ],
        ),
        NogmGradientButton(
          label: 'رجوع',
          onPressed: () => Navigator.maybePop(context),
        ),
      ],
    );
  }

  Widget _stat(IconData icon, String text, List<Color> g) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Row(
      children: [
        NogmIconBox(icon: icon, gradient: g),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.textOnDark,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _review(int i, NogmQuizResult r) {
    final q = widget.quiz.questions[i];
    String optionText(String? idx) {
      final n = int.tryParse(idx ?? '');
      return n != null && n >= 0 && n < q.options.length ? q.options[n] : '—';
    }

    final right = optionText(r.correctAnswers.elementAtOrNull(i));
    final mine = optionText(_answers[i]);
    final ok =
        _answers[i] != '' && _answers[i] == r.correctAnswers.elementAtOrNull(i);
    final tint = ok ? AppColors.success : AppColors.danger;
    return Container(
      key: Key('nogm-review-$i-${ok ? 'right' : 'wrong'}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tint.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ok ? Icons.check_circle : Icons.cancel, color: tint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${i + 1}. ${q.text}',
                  style: const TextStyle(
                    color: AppColors.textOnDark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'إجابتك: $mine',
            style: const TextStyle(color: AppColors.textOnDarkMuted),
          ),
          if (!ok)
            Text(
              'الإجابة الصح: $right',
              style: const TextStyle(
                color: AppColors.textOnDark,
                fontWeight: FontWeight.bold,
              ),
            ),
        ],
      ),
    );
  }

  Widget _failed() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 64),
          const SizedBox(height: 12),
          _t(_error ?? 'حصلت مشكلة', size: 18, bold: true),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.maybePop(context),
            child: const Text('رجوع'),
          ),
        ],
      ),
    ),
  );
}
