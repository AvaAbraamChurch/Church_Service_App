import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_quiz_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';

import '../bible_widgets.dart';

/// The quiz a child opened by scanning its QR: one question at a time, a
/// single submission, then the result once a servant's device grades it.
class BibleQuizTakeScreen extends StatelessWidget {
  final UserModel user;
  final BibleQuizQrPayload payload;

  const BibleQuizTakeScreen({
    super.key,
    required this.user,
    required this.payload,
  });

  @override
  Widget build(BuildContext context) {
    final repo = BibleQuizRepository();
    return ThemedScaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: BibleStyle.appBar('مسابقة درس الكتاب'),
          body: StreamBuilder<BibleQuizModel?>(
            stream: repo.watchQuiz(payload.quizId),
            builder: (context, quizSnap) {
              if (quizSnap.hasError) {
                return const BibleMessage(
                  icon: Icons.error_outline,
                  text: 'تعذر فتح المسابقة',
                );
              }
              if (quizSnap.connectionState == ConnectionState.waiting) {
                return const BibleMessage(
                  icon: Icons.quiz_rounded,
                  text: 'جارِ فتح المسابقة…',
                  loading: true,
                );
              }
              final quiz = quizSnap.data;
              if (quiz == null) {
                return const BibleMessage(
                  icon: Icons.help_outline,
                  text: 'المسابقة دي مش موجودة',
                );
              }
              return StreamBuilder<BibleQuizSubmission?>(
                stream: repo.watchMySubmission(quiz.id, user.id),
                builder: (context, subSnap) {
                  if (subSnap.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  }
                  final mine = subSnap.data;
                  if (mine != null) {
                    return _ResultView(quiz: quiz, submission: mine);
                  }
                  final staff = BibleQuizRepository.isStaff(user);
                  if (!staff && !quiz.isOpenToClass(user.userClass)) {
                    return const BibleMessage(
                      icon: Icons.block,
                      text: 'المسابقة دي مش لفصلك',
                    );
                  }
                  if (!quiz.isOpen) {
                    return const BibleMessage(
                      icon: Icons.lock_clock,
                      text: 'المسابقة مقفولة دلوقتي',
                      subtext: 'هتتفتح وقت الدرس — جرّب تاني بعدين',
                    );
                  }
                  if (quiz.questions.isEmpty) {
                    return const BibleMessage(
                      icon: Icons.quiz_outlined,
                      text: 'المسابقة لسه مافيهاش أسئلة',
                    );
                  }
                  return _QuizForm(user: user, quiz: quiz, code: payload.code);
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _QuizForm extends StatefulWidget {
  final UserModel user;
  final BibleQuizModel quiz;
  final String code;
  const _QuizForm({required this.user, required this.quiz, required this.code});

  @override
  State<_QuizForm> createState() => _QuizFormState();
}

class _QuizFormState extends State<_QuizForm> {
  /// Encoded answer per question ('' = skipped), see [BibleQuizAnswers].
  /// Order questions start in the order shown, so they always count as
  /// answered.
  late final List<String> _answers = [
    for (final q in widget.quiz.questions)
      q.type == BibleQuizQuestionType.order
          ? BibleQuizAnswers.encodeIndexes(
              List.generate(q.options.length, (i) => i),
            )
          : '',
  ];
  final Map<int, TextEditingController> _fill = {};
  int _index = 0;

  @override
  void dispose() {
    for (final c in _fill.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _fillController(int i) =>
      _fill.putIfAbsent(i, () => TextEditingController(text: _answers[i]));
  bool _sending = false;
  String? _error;

  BibleQuizQuestion get _q => widget.quiz.questions[_index];
  bool get _last => _index == widget.quiz.questions.length - 1;

  Future<void> _submit() async {
    final skipped = _answers.where((a) => a.trim().isEmpty).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text(
            'إرسال الإجابات؟',
            style: TextStyle(fontFamily: BibleStyle.uiFont),
          ),
          content: Text(
            skipped > 0
                ? 'لسه فيه ${toArabicDigits(skipped)} سؤال من غير إجابة. '
                      'مش هتقدر تغيّر إجاباتك بعد الإرسال.'
                : 'مش هتقدر تغيّر إجاباتك بعد الإرسال.',
            style: const TextStyle(fontFamily: BibleStyle.uiFont),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إرسال'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await BibleQuizRepository().submit(
        quiz: widget.quiz,
        user: widget.user,
        answers: _answers,
        code: widget.code,
      );
      // The submission stream swaps this form for the result view.
    } on BibleQuizSubmitException catch (e) {
      if (!mounted) return;
      // Already answered: the submission stream shows the result instead.
      if (e.code == 'already_submitted') return;
      setState(() {
        _sending = false;
        _error = e.messageAr;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'تعذر إرسال الإجابات، تحقق من الاتصال وجرّب تاني';
      });
    }
  }

  static const _hint = TextStyle(
    fontFamily: BibleStyle.uiFont,
    fontSize: 12,
    color: AppColors.textOnLightMuted,
  );

  List<Widget> _answerInput() {
    final i = _index;
    final q = _q;
    switch (q.type) {
      case BibleQuizQuestionType.single:
      case BibleQuizQuestionType.trueFalse:
        final picked = int.tryParse(_answers[i]);
        return [
          for (var o = 0; o < q.options.length; o++)
            _OptionTile(
              label: q.options[o],
              letter: o,
              selected: picked == o,
              onTap: _sending ? null : () => setState(() => _answers[i] = '$o'),
            ),
        ];
      case BibleQuizQuestionType.multi:
        final picked = BibleQuizAnswers.decodeIndexes(_answers[i]).toSet();
        return [
          const Text('اختار كل الإجابات الصح', style: _hint),
          const SizedBox(height: AppSpacing.sm),
          for (var o = 0; o < q.options.length; o++)
            _OptionTile(
              label: q.options[o],
              letter: o,
              selected: picked.contains(o),
              multi: true,
              onTap: _sending
                  ? null
                  : () => setState(() {
                      if (!picked.remove(o)) picked.add(o);
                      _answers[i] = BibleQuizAnswers.encodeMulti(picked);
                    }),
            ),
        ];
      case BibleQuizQuestionType.fill:
        return [
          TextField(
            controller: _fillController(i),
            enabled: !_sending,
            textInputAction: TextInputAction.done,
            style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 18),
            onChanged: (v) => _answers[i] = v.trim(),
            decoration: const InputDecoration(
              hintText: 'اكتب إجابتك هنا',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: AppRadius.input),
            ),
          ),
        ];
      case BibleQuizQuestionType.order:
        final order = BibleQuizAnswers.decodeIndexes(_answers[i]);
        return [
          const Text('اسحب الأحداث ورتّبها من الأول للآخر', style: _hint),
          const SizedBox(height: AppSpacing.sm),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            // ignore: deprecated_member_use
            onReorder: (from, to) {
              if (_sending) return;
              setState(() {
                if (to > from) to--;
                final item = order.removeAt(from);
                order.insert(to, item);
                _answers[i] = BibleQuizAnswers.encodeIndexes(order);
              });
            },
            children: [
              for (var k = 0; k < order.length; k++)
                ReorderableDragStartListener(
                  key: ValueKey('q$i-${order[k]}'),
                  index: k,
                  child: _OrderTile(
                    draggable: true,
                    position: k,
                    label: order[k] >= 0 && order[k] < q.options.length
                        ? q.options[order[k]]
                        : '',
                  ),
                ),
            ],
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.quiz.questions.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.quiz.title,
                style: const TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 18,
                  color: Colors.white,
                ),
              ),
              if (widget.quiz.description.isNotEmpty)
                Text(
                  widget.quiz.description,
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 12,
                    color: AppColors.textOnDarkMuted,
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (_index + 1) / total,
                        minHeight: 8,
                        color: AppColors.accent,
                        backgroundColor: AppColors.surfaceMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    '${toArabicDigits(_index + 1)} / ${toArabicDigits(total)}',
                    style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              if (widget.quiz.pointsPerCorrect > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    '${toArabicDigits(widget.quiz.pointsPerCorrect)} نقاط لكل إجابة صح',
                    style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 12,
                      color: AppColors.accent,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
              color: BibleStyle.page,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppRadius.lg),
              ),
            ),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Text(
                  _q.text,
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 19,
                    height: 1.6,
                    color: teal900,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                ..._answerInput(),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Container(
          color: BibleStyle.page,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                if (_index > 0)
                  OutlinedButton(
                    onPressed: _sending ? null : () => setState(() => _index--),
                    child: const Text(
                      'السابق',
                      style: TextStyle(fontFamily: BibleStyle.uiFont),
                    ),
                  ),
                const Spacer(),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        readableFilled(_last ? AppColors.success : teal600),
                    foregroundColor: onColorFor(
                        readableFilled(_last ? AppColors.success : teal600)),
                  ),
                  onPressed: _sending
                      ? null
                      : (_last ? _submit : () => setState(() => _index++)),
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(_last ? Icons.send_rounded : Icons.chevron_left),
                  label: Text(
                    _last ? 'إرسال الإجابات' : 'التالي',
                    style: const TextStyle(fontFamily: BibleStyle.uiFont),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String label;
  final int letter;
  final bool selected;
  final VoidCallback? onTap;

  /// Square checkbox look (several answers can be picked).
  final bool multi;

  /// Shown after grading: true = the right answer, false = the child's
  /// wrong pick, null = neutral.
  final bool? verdict;

  const _OptionTile({
    required this.label,
    required this.letter,
    required this.selected,
    this.onTap,
    this.multi = false,
    this.verdict,
  });

  static const _letters = ['أ', 'ب', 'ج', 'د', 'هـ', 'و'];

  @override
  Widget build(BuildContext context) {
    final Color border;
    final Color fill;
    if (verdict == true) {
      border = AppColors.success;
      fill = AppColors.success.withValues(alpha: 0.12);
    } else if (verdict == false) {
      border = AppColors.danger;
      fill = AppColors.danger.withValues(alpha: 0.10);
    } else if (selected) {
      border = teal600;
      fill = teal50;
    } else {
      border = const Color(0x22000000);
      fill = Colors.white;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: fill,
        borderRadius: AppRadius.button,
        child: InkWell(
          borderRadius: AppRadius.button,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              borderRadius: AppRadius.button,
              border: Border.all(color: border, width: selected ? 2 : 1),
            ),
            child: Row(
              children: [
                if (multi)
                  Icon(
                    selected
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    color: selected ? teal600 : AppColors.textOnLightMuted,
                  )
                else
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: selected ? teal600 : teal50,
                    child: Text(
                      letter < _letters.length
                          ? _letters[letter]
                          : '${letter + 1}',
                      style: TextStyle(
                        fontFamily: BibleStyle.uiFont,
                        fontSize: 13,
                        color: selected ? Colors.white : teal700,
                      ),
                    ),
                  ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 15,
                      color: teal900,
                    ),
                  ),
                ),
                if (verdict == true)
                  const Icon(Icons.check_circle, color: AppColors.success),
                if (verdict == false)
                  const Icon(Icons.cancel, color: AppColors.danger),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// After submitting: "waiting for grading", then the score and a review.
class _ResultView extends StatelessWidget {
  final BibleQuizModel quiz;
  final BibleQuizSubmission submission;
  const _ResultView({required this.quiz, required this.submission});

  @override
  Widget build(BuildContext context) {
    final s = submission;
    final total = quiz.questions.length;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: s.graded ? AppColors.accentDark : AppColors.surface,
            borderRadius: AppRadius.card,
          ),
          child: Column(
            children: [
              Icon(
                s.graded ? Icons.emoji_events_rounded : Icons.hourglass_top,
                size: 48,
                color: Colors.white,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                s.graded
                    ? '${toArabicDigits(s.correctCount)} من ${toArabicDigits(total)} إجابات صحيحة'
                    : 'تم إرسال إجاباتك ✅',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                s.graded
                    ? (s.awardedPoints > 0
                          ? 'كسبت ${toArabicDigits(s.awardedPoints)} نقطة 🎉'
                          : 'شكراً لمشاركتك!')
                    : 'النتيجة هتظهر هنا أول ما الخادم يصحح',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 14,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
        if (s.graded && s.correctAnswers.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          for (var i = 0; i < total; i++) _review(i),
        ],
      ],
    );
  }

  Widget _review(int i) {
    final q = quiz.questions[i];
    final mine = i < submission.answers.length ? submission.answers[i] : '';
    final right = i < submission.correctAnswers.length
        ? submission.correctAnswers[i]
        : '';
    final ok = BibleQuizAnswers.isCorrect(q.type, mine, right);
    final skipped = mine.trim().isEmpty;

    final details = <Widget>[];
    switch (q.type) {
      case BibleQuizQuestionType.single:
      case BibleQuizQuestionType.trueFalse:
      case BibleQuizQuestionType.multi:
        final mineSet = BibleQuizAnswers.decodeIndexes(mine).toSet();
        final rightSet = BibleQuizAnswers.decodeIndexes(right).toSet();
        for (var o = 0; o < q.options.length; o++) {
          details.add(
            _OptionTile(
              label: q.options[o],
              letter: o,
              selected: mineSet.contains(o),
              multi: q.type == BibleQuizQuestionType.multi,
              verdict: rightSet.contains(o)
                  ? true
                  : (mineSet.contains(o) ? false : null),
            ),
          );
        }
      case BibleQuizQuestionType.fill:
        if (!skipped) {
          details.add(
            _line('إجابتك: $mine', ok ? AppColors.success : AppColors.danger),
          );
        }
        if (!ok) {
          final acc = BibleQuizAnswers.acceptedFill(right);
          details.add(
            _line(
              'الإجابة الصحيحة: ${acc.isEmpty ? '' : acc.join(' أو ')}',
              AppColors.success,
            ),
          );
        }
      case BibleQuizQuestionType.order:
        final rightOrder = BibleQuizAnswers.decodeIndexes(right);
        if (!ok) {
          details.add(_line('الترتيب الصح:', AppColors.success));
        }
        for (var k = 0; k < rightOrder.length; k++) {
          final ix = rightOrder[k];
          details.add(
            _OrderTile(
              position: k,
              label: ix >= 0 && ix < q.options.length ? q.options[ix] : '',
              verdict: ok ? true : null,
            ),
          );
        }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: BibleStyle.page,
        borderRadius: AppRadius.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '${toArabicDigits(i + 1)}. ${q.text}',
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 15,
                    color: teal900,
                  ),
                ),
              ),
              Icon(
                ok ? Icons.check_circle : Icons.cancel,
                color: ok ? AppColors.success : AppColors.danger,
              ),
            ],
          ),
          if (skipped)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'ماجاوبتش على السؤال ده',
                style: TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 12,
                  color: AppColors.textOnLightMuted,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          ...details,
        ],
      ),
    );
  }

  Widget _line(String text, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: BibleStyle.uiFont,
        fontSize: 14,
        color: color,
      ),
    ),
  );
}

/// One event in an "order the events" question.
class _OrderTile extends StatelessWidget {
  final int position;
  final String label;
  final bool? verdict;
  final bool draggable;
  const _OrderTile({
    this.draggable = false,
    required this.position,
    required this.label,
    this.verdict,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: verdict == true
              ? AppColors.success.withValues(alpha: 0.12)
              : Colors.white,
          borderRadius: AppRadius.button,
          border: Border.all(
            color: verdict == true
                ? AppColors.success
                : const Color(0x22000000),
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: teal600,
              child: Text(
                toArabicDigits(position + 1),
                style: const TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 15,
                  color: teal900,
                ),
              ),
            ),
            if (draggable)
              const Icon(
                Icons.drag_indicator,
                color: AppColors.textOnLightMuted,
              ),
          ],
        ),
      ),
    );
  }
}
