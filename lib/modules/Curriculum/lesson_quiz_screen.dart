import 'package:church/core/models/competitions/competition_model.dart';
import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/core/services/lesson_progress_service.dart';
import 'package:flutter/material.dart';

import '../Home/stitch_widgets.dart';

/// Practice quiz for a weekly lesson: one question at a time, then the score
/// and a review. Pops with the number of correct answers.
class LessonQuizScreen extends StatefulWidget {
  final WeeklyLessonModel lesson;
  const LessonQuizScreen({super.key, required this.lesson});

  @override
  State<LessonQuizScreen> createState() => _LessonQuizScreenState();
}

class _LessonQuizScreenState extends State<LessonQuizScreen> {
  int _i = 0;
  final Map<int, Set<String>> _answers = {};
  int? _score;

  List<QuestionModel> get _quiz => widget.lesson.quiz;

  void _pick(QuestionModel q, String id) {
    setState(() {
      final set = _answers.putIfAbsent(_i, () => <String>{});
      if (q.type == QuestionType.multipleChoice) {
        set.contains(id) ? set.remove(id) : set.add(id);
      } else {
        set
          ..clear()
          ..add(id);
      }
    });
  }

  void _next() {
    if (_i < _quiz.length - 1) {
      setState(() => _i++);
    } else {
      setState(() => _score = gradeQuiz(_quiz, _answers));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      child: StitchScaffold(
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: AppBar(
            backgroundColor: const Color(0xCC00222A),
            foregroundColor: Colors.white,
            title: const Text('اختبار الدرس'),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context, _score),
            ),
          ),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: _score == null ? _question() : _result(),
        ),
      ),
    );
  }

  Widget _question() {
    final q = _quiz[_i];
    final picked = _answers[_i] ?? const <String>{};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StitchProgress(
          value: (_i + 1) / _quiz.length,
          label: 'سؤال ${_i + 1} من ${_quiz.length}',
          color: Stitch.gold,
        ),
        const SizedBox(height: 16),
        StitchCard(
          child: Text(
            q.questionText,
            key: const Key('lesson-quiz-question'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.bold,
              height: 1.6,
            ),
          ),
        ),
        if (q.type == QuestionType.multipleChoice)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'اختار كل الإجابات الصح',
              style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
            ),
          ),
        for (final o in q.answerOptions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: picked.contains(o.id)
                  ? Stitch.gold.withValues(alpha: 0.25)
                  : Stitch.card,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: Key('lesson-quiz-option-${o.id}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => _pick(q, o.id),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: picked.contains(o.id)
                          ? Stitch.gold
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        picked.contains(o.id)
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked,
                        color: picked.contains(o.id)
                            ? Stitch.gold
                            : Stitch.inkMuted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          o.answerText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        StitchButton(
          key: const Key('lesson-quiz-next'),
          label: _i < _quiz.length - 1 ? 'التالي' : 'إنهاء وعرض النتيجة',
          icon: Icons.arrow_back_rounded,
          gold: _i == _quiz.length - 1,
          onPressed: picked.isEmpty ? null : _next,
        ),
      ],
    );
  }

  Widget _result() {
    final s = _score!;
    final total = _quiz.length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StitchCard(
          highlighted: true,
          child: Column(
            children: [
              Icon(
                s == total ? Icons.emoji_events_rounded : Icons.stars_rounded,
                color: Stitch.gold,
                size: 56,
              ),
              const SizedBox(height: 8),
              Text(
                '$s / $total',
                key: const Key('lesson-quiz-score'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                s == total
                    ? 'ممتاز! كل الإجابات صح 🌟'
                    : s >= total / 2
                    ? 'شاطر! راجع الأسئلة اللي فاتتك'
                    : 'ولا يهمك، اقرا القصة تاني وجرّب',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Stitch.ink),
              ),
            ],
          ),
        ),
        const StitchHeading('مراجعة الإجابات'),
        for (var i = 0; i < total; i++) _reviewTile(i),
        StitchButton(
          key: const Key('lesson-quiz-done'),
          label: 'رجوع للدرس',
          onPressed: () => Navigator.pop(context, s),
        ),
      ],
    );
  }

  Widget _reviewTile(int i) {
    final q = _quiz[i];
    final picked = _answers[i] ?? const <String>{};
    final ok = isAnswerCorrect(q, picked);
    String names(Iterable<String> ids) => q.answerOptions
        .where((o) => ids.contains(o.id))
        .map((o) => o.answerText)
        .join('، ');
    final correctIds = q.type == QuestionType.multipleChoice
        ? (q.correctAnswerIds ?? const <String>[])
        : [?q.correctAnswerId];
    return StitchCard(
      key: Key('lesson-quiz-review-$i-${ok ? 'right' : 'wrong'}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: ok ? Stitch.mint : const Color(0xFFFF8A80),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  q.questionText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'إجابتك: ${names(picked)}',
            style: const TextStyle(color: Stitch.inkMuted, fontSize: 13),
          ),
          if (!ok)
            Text(
              'الإجابة الصح: ${names(correctIds)}',
              style: const TextStyle(color: Stitch.mint, fontSize: 13),
            ),
        ],
      ),
    );
  }
}
