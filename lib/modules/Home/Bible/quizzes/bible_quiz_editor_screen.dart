import 'dart:math';

import 'package:church/core/models/Classes/classes_model.dart';
import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_quiz_repository.dart';
import 'package:church/core/repositories/classes_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';

import '../bible_widgets.dart';

/// Create (or, with [quiz] + [key], edit) a Bible-study quiz.
/// Pops with the quiz id after saving.
class BibleQuizEditorScreen extends StatefulWidget {
  final UserModel host;
  final BibleQuizModel? quiz;
  final BibleQuizKey? quizKey;

  const BibleQuizEditorScreen({
    super.key,
    required this.host,
    this.quiz,
    this.quizKey,
  });

  @override
  State<BibleQuizEditorScreen> createState() => _BibleQuizEditorScreenState();
}

class _QuestionDraft {
  BibleQuizQuestionType type;
  final TextEditingController text;

  /// Choices (single / multi) or events in the RIGHT order (order).
  final List<TextEditingController> options;

  /// Right option for single / true-false (0 = صح, 1 = غلط).
  int correct;

  /// Right options for multi.
  final Set<int> correctSet;

  /// Accepted answers for fill-in.
  final List<TextEditingController> accepted;

  _QuestionDraft({
    this.type = BibleQuizQuestionType.single,
    String text = '',
    List<String>? options,
    this.correct = 0,
    Set<int>? correctSet,
    List<String>? accepted,
  }) : text = TextEditingController(text: text),
       options = [
         for (final o in (options ?? const ['', '']))
           TextEditingController(text: o),
       ],
       correctSet = correctSet ?? <int>{},
       accepted = [
         for (final a in (accepted ?? const ['']))
           TextEditingController(text: a),
       ];

  /// Rebuilds an editable draft from a stored question + its key.
  factory _QuestionDraft.fromStored(BibleQuizQuestion q, String key) {
    switch (q.type) {
      case BibleQuizQuestionType.fill:
        final acc = BibleQuizAnswers.acceptedFill(key);
        return _QuestionDraft(
          type: q.type,
          text: q.text,
          accepted: acc.isEmpty ? null : acc,
        );
      case BibleQuizQuestionType.multi:
        return _QuestionDraft(
          type: q.type,
          text: q.text,
          options: q.options,
          correctSet: BibleQuizAnswers.decodeIndexes(
            key,
          ).where((i) => i >= 0 && i < q.options.length).toSet(),
        );
      case BibleQuizQuestionType.order:
        // Stored options are shuffled; the key lists them in the right order.
        final ix = BibleQuizAnswers.decodeIndexes(key);
        final valid =
            ix.length == q.options.length &&
            ix.every((i) => i >= 0 && i < q.options.length);
        return _QuestionDraft(
          type: q.type,
          text: q.text,
          options: valid ? [for (final i in ix) q.options[i]] : q.options,
        );
      case BibleQuizQuestionType.single:
      case BibleQuizQuestionType.trueFalse:
        final c = int.tryParse(key.trim()) ?? 0;
        return _QuestionDraft(
          type: q.type,
          text: q.text,
          options: q.type == BibleQuizQuestionType.single ? q.options : null,
          correct: c < 0 ? 0 : c,
        );
    }
  }

  int get minOptions => type == BibleQuizQuestionType.order ? 3 : 2;
  int get maxOptions => type == BibleQuizQuestionType.order ? 6 : 4;

  void setType(BibleQuizQuestionType t) {
    type = t;
    correct = 0;
    correctSet.clear();
    while (options.length < minOptions) {
      options.add(TextEditingController());
    }
    while (options.length > maxOptions) {
      options.removeLast().dispose();
    }
  }

  void removeOption(int o) {
    options.removeAt(o).dispose();
    if (correct >= options.length) {
      correct = 0;
    } else if (correct > o) {
      correct--;
    }
    final shifted = {
      for (final i in correctSet)
        if (i != o) (i > o ? i - 1 : i),
    };
    correctSet
      ..clear()
      ..addAll(shifted);
  }

  /// Returns an Arabic error, or null when the question is complete.
  String? validate(String n) {
    if (text.text.trim().isEmpty) return 'اكتب نص السؤال $n';
    switch (type) {
      case BibleQuizQuestionType.trueFalse:
        return null;
      case BibleQuizQuestionType.fill:
        if (accepted.every((a) => a.text.trim().isEmpty)) {
          return 'اكتب الإجابة الصحيحة للسؤال $n';
        }
        return null;
      case BibleQuizQuestionType.single:
      case BibleQuizQuestionType.multi:
      case BibleQuizQuestionType.order:
        if (options.any((o) => o.text.trim().isEmpty)) {
          return type == BibleQuizQuestionType.order
              ? 'اكمل كل الأحداث في السؤال $n'
              : 'اكمل كل الاختيارات في السؤال $n';
        }
        if (type == BibleQuizQuestionType.multi && correctSet.isEmpty) {
          return 'اختار الإجابات الصحيحة للسؤال $n';
        }
        return null;
    }
  }

  /// The question children see + its encoded answer key.
  (BibleQuizQuestion, String) build(Random rnd) {
    final t = text.text.trim();
    final opts = [for (final o in options) o.text.trim()];
    switch (type) {
      case BibleQuizQuestionType.trueFalse:
        return (
          BibleQuizQuestion(
            type: type,
            text: t,
            options: BibleQuizQuestion.trueFalseOptions,
          ),
          '$correct',
        );
      case BibleQuizQuestionType.fill:
        return (
          BibleQuizQuestion(type: type, text: t, options: const []),
          [
            for (final a in accepted)
              if (a.text.trim().isNotEmpty) a.text.trim(),
          ].join('\n'),
        );
      case BibleQuizQuestionType.multi:
        return (
          BibleQuizQuestion(type: type, text: t, options: opts),
          BibleQuizAnswers.encodeMulti(correctSet),
        );
      case BibleQuizQuestionType.order:
        // Shuffle what children see (never already in the right order);
        // the key lists the shuffled positions in the right order.
        final perm = List<int>.generate(opts.length, (i) => i);
        do {
          perm.shuffle(rnd);
        } while (opts.length > 1 &&
            List.generate(perm.length, (i) => perm[i] == i).every((e) => e));
        return (
          BibleQuizQuestion(
            type: type,
            text: t,
            options: [for (final p in perm) opts[p]],
          ),
          BibleQuizAnswers.encodeIndexes([
            for (var j = 0; j < opts.length; j++) perm.indexOf(j),
          ]),
        );
      case BibleQuizQuestionType.single:
        return (
          BibleQuizQuestion(type: type, text: t, options: opts),
          '$correct',
        );
    }
  }

  void dispose() {
    text.dispose();
    for (final o in [...options, ...accepted]) {
      o.dispose();
    }
  }
}

class _BibleQuizEditorScreenState extends State<BibleQuizEditorScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final Set<String> _classes = {};
  bool _allClasses = false;
  int _points = 2;
  final List<_QuestionDraft> _questions = [];
  bool _saving = false;
  String? _error;

  bool get _editing => widget.quiz != null;

  static const _label = TextStyle(
    fontFamily: BibleStyle.uiFont,
    fontSize: 14,
    color: AppColors.textOnLight,
  );

  @override
  void initState() {
    super.initState();
    final q = widget.quiz;
    if (q != null) {
      _title.text = q.title;
      _description.text = q.description;
      _classes.addAll(q.targetClasses);
      _allClasses = q.targetClasses.isEmpty;
      _points = q.pointsPerCorrect;
      final key = widget.quizKey?.answers ?? const <String>[];
      for (var i = 0; i < q.questions.length; i++) {
        _questions.add(
          _QuestionDraft.fromStored(
            q.questions[i],
            i < key.length ? key[i] : '',
          ),
        );
      }
    } else {
      final c = widget.host.userClass.trim();
      if (c.isNotEmpty) {
        _classes.add(c);
      } else {
        _allClasses = true;
      }
      _questions.add(_QuestionDraft());
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  String? _validate() {
    if (_title.text.trim().isEmpty) return 'اكتب عنوان المسابقة';
    if (!_allClasses && _classes.isEmpty) return 'اختر فصلاً واحداً على الأقل';
    if (_questions.isEmpty) return 'أضف سؤالاً واحداً على الأقل';
    for (var i = 0; i < _questions.length; i++) {
      final err = _questions[i].validate(toArabicDigits(i + 1));
      if (err != null) return err;
    }
    return null;
  }

  Future<void> _save() async {
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final rnd = Random();
    final built = [for (final q in _questions) q.build(rnd)];
    final questions = [for (final b in built) b.$1];
    final answers = [for (final b in built) b.$2];
    final classes = _allClasses ? const <String>[] : _classes.toList();
    final repo = BibleQuizRepository();
    try {
      String id;
      if (_editing) {
        id = widget.quiz!.id;
        await repo.updateQuiz(
          quizId: id,
          title: _title.text.trim(),
          description: _description.text.trim(),
          targetClasses: classes,
          questions: questions,
          answers: answers,
          pointsPerCorrect: _points,
        );
      } else {
        id = await repo.createQuiz(
          host: widget.host,
          title: _title.text.trim(),
          description: _description.text.trim(),
          targetClasses: classes,
          questions: questions,
          answers: answers,
          pointsPerCorrect: _points,
        );
      }
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'تعذر حفظ المسابقة، تحقق من الاتصال';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: BibleStyle.appBar(
            _editing ? 'تعديل المسابقة' : 'مسابقة جديدة',
          ),
          body: Container(
            margin: const EdgeInsets.only(top: AppSpacing.sm),
            decoration: const BoxDecoration(
              color: BibleStyle.page,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppRadius.lg),
              ),
            ),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'عنوان المسابقة',
                    hintText: 'مثال: مثل الابن الضال',
                    border: OutlineInputBorder(borderRadius: AppRadius.input),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _description,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'وصف أو شاهد الدرس (اختياري)',
                    hintText: 'مثال: لو ١٥: ١١-٣٢',
                    border: OutlineInputBorder(borderRadius: AppRadius.input),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const Text('الفصول اللي تقدر تجاوب', style: _label),
                const SizedBox(height: AppSpacing.sm),
                _classPicker(),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    const Expanded(
                      child: Text('نقاط لكل إجابة صحيحة', style: _label),
                    ),
                    IconButton(
                      onPressed: _points > 0
                          ? () => setState(() => _points--)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text(
                      toArabicDigits(_points),
                      style: const TextStyle(
                        fontFamily: BibleStyle.uiFont,
                        fontSize: 18,
                        color: teal900,
                      ),
                    ),
                    IconButton(
                      onPressed: _points < 50
                          ? () => setState(() => _points++)
                          : null,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                Text(
                  'أقصى نقاط: ${toArabicDigits(_points * _questions.length)}',
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 12,
                    color: AppColors.textOnLightMuted,
                  ),
                ),
                const Divider(height: AppSpacing.xxl),
                for (var i = 0; i < _questions.length; i++) _questionCard(i),
                OutlinedButton.icon(
                  onPressed: () =>
                      setState(() => _questions.add(_QuestionDraft())),
                  icon: const Icon(Icons.add),
                  label: const Text(
                    'إضافة سؤال',
                    style: TextStyle(fontFamily: BibleStyle.uiFont),
                  ),
                ),
                if (_editing) ...[
                  const SizedBox(height: AppSpacing.md),
                  const Text(
                    'تعديل الإجابات الصحيحة لا يغيّر نتايج اللي اتصححت قبل كده.',
                    style: TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 12,
                      color: AppColors.textOnLightMuted,
                    ),
                  ),
                ],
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
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: teal600,
                    foregroundColor: onColorFor(teal600),
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                    ),
                  ),
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    _editing ? 'حفظ التعديلات' : 'حفظ المسابقة',
                    style: const TextStyle(fontFamily: BibleStyle.uiFont),
                  ),
                ),
                const SizedBox(height: AppSpacing.huge),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _classPicker() {
    return StreamBuilder<List<Model>>(
      stream: ClassesRepository().getAllClasses(),
      builder: (context, snap) {
        final names = (snap.data ?? const <Model>[])
            .map((c) => (c.name ?? '').trim())
            .where((n) => n.isNotEmpty)
            .toList();
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            FilterChip(
              label: const Text(
                'كل الفصول',
                style: TextStyle(fontFamily: BibleStyle.uiFont),
              ),
              selected: _allClasses,
              onSelected: (v) => setState(() => _allClasses = v),
            ),
            if (!_allClasses)
              for (final n in {...names, ..._classes})
                FilterChip(
                  label: Text(
                    n,
                    style: const TextStyle(fontFamily: BibleStyle.uiFont),
                  ),
                  selected: _classes.contains(n),
                  onSelected: (v) =>
                      setState(() => v ? _classes.add(n) : _classes.remove(n)),
                ),
          ],
        );
      },
    );
  }

  Widget _questionCard(int i) {
    final q = _questions[i];
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: AppRadius.card,
        boxShadow: AppElevation.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: teal600,
                child: Text(
                  toArabicDigits(i + 1),
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 13,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<BibleQuizQuestionType>(
                    value: q.type,
                    isExpanded: true,
                    style: _label,
                    items: [
                      for (final t in BibleQuizQuestionType.values)
                        DropdownMenuItem(value: t, child: Text(t.labelAr)),
                    ],
                    onChanged: (t) {
                      if (t != null) setState(() => q.setType(t));
                    },
                  ),
                ),
              ),
              if (_questions.length > 1)
                IconButton(
                  tooltip: 'حذف السؤال',
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                  onPressed: () => setState(() {
                    _questions.removeAt(i).dispose();
                  }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: q.text,
            maxLines: null,
            decoration: InputDecoration(
              hintText: switch (q.type) {
                BibleQuizQuestionType.trueFalse =>
                  'اكتب الجملة، مثال: الابن الضال رجع لأبوه',
                BibleQuizQuestionType.fill =>
                  'اكتب الجملة واستخدم ___ مكان الكلمة الناقصة',
                BibleQuizQuestionType.order => 'مثال: رتّب أحداث القصة',
                _ => 'اكتب السؤال',
              },
              border: const OutlineInputBorder(borderRadius: AppRadius.input),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ..._answerEditor(q),
        ],
      ),
    );
  }

  static const _hint = TextStyle(
    fontFamily: BibleStyle.uiFont,
    fontSize: 12,
    color: AppColors.textOnLightMuted,
  );

  Widget _addButton(String label, VoidCallback onPressed) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.add, size: 18),
      label: Text(label, style: const TextStyle(fontFamily: BibleStyle.uiFont)),
    ),
  );

  Widget _markIcon({
    required bool on,
    required bool multi,
    required VoidCallback onTap,
  }) => IconButton(
    tooltip: 'الإجابة الصحيحة',
    onPressed: onTap,
    icon: Icon(
      on
          ? (multi ? Icons.check_box_rounded : Icons.check_circle_rounded)
          : (multi
                ? Icons.check_box_outline_blank_rounded
                : Icons.radio_button_unchecked),
      color: on ? AppColors.success : AppColors.textOnLightMuted,
    ),
  );

  List<Widget> _answerEditor(_QuestionDraft q) {
    switch (q.type) {
      case BibleQuizQuestionType.trueFalse:
        return [
          const Text('الإجابة الصحيحة', style: _hint),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              for (var o = 0; o < 2; o++) ...[
                Expanded(
                  child: ChoiceChip(
                    label: SizedBox(
                      width: double.infinity,
                      child: Text(
                        BibleQuizQuestion.trueFalseOptions[o],
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontFamily: BibleStyle.uiFont),
                      ),
                    ),
                    selected: q.correct == o,
                    selectedColor: AppColors.success.withValues(alpha: 0.2),
                    onSelected: (_) => setState(() => q.correct = o),
                  ),
                ),
                if (o == 0) const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
        ];
      case BibleQuizQuestionType.fill:
        return [
          const Text(
            'الإجابات المقبولة — التصحيح بيتجاهل التشكيل والهمزات والمسافات',
            style: _hint,
          ),
          for (var a = 0; a < q.accepted.length; a++)
            Row(
              children: [
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: Icon(Icons.check, color: AppColors.success, size: 20),
                ),
                Expanded(
                  child: TextField(
                    controller: q.accepted[a],
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: a == 0
                          ? 'الإجابة الصحيحة'
                          : 'إجابة تانية مقبولة',
                    ),
                  ),
                ),
                if (q.accepted.length > 1)
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () =>
                        setState(() => q.accepted.removeAt(a).dispose()),
                  ),
              ],
            ),
          if (q.accepted.length < 5)
            _addButton(
              'إجابة تانية مقبولة',
              () => setState(() => q.accepted.add(TextEditingController())),
            ),
        ];
      case BibleQuizQuestionType.order:
        return [
          const Text(
            'اكتب الأحداث بالترتيب الصح — هتظهر للمخدوم متلخبطة',
            style: _hint,
          ),
          for (var o = 0; o < q.options.length; o++)
            Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    '${toArabicDigits(o + 1)}.',
                    style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      color: teal700,
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: q.options[o],
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'الحدث ${toArabicDigits(o + 1)}',
                    ),
                  ),
                ),
                if (q.options.length > q.minOptions)
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => q.removeOption(o)),
                  ),
              ],
            ),
          if (q.options.length < q.maxOptions)
            _addButton(
              'حدث آخر',
              () => setState(() => q.options.add(TextEditingController())),
            ),
        ];
      case BibleQuizQuestionType.single:
      case BibleQuizQuestionType.multi:
        final multi = q.type == BibleQuizQuestionType.multi;
        return [
          Text(
            multi
                ? 'الاختيارات — علّم على كل الإجابات الصحيحة'
                : 'الاختيارات — اختار الإجابة الصحيحة بالدايرة',
            style: _hint,
          ),
          for (var o = 0; o < q.options.length; o++)
            Row(
              children: [
                _markIcon(
                  on: multi ? q.correctSet.contains(o) : q.correct == o,
                  multi: multi,
                  onTap: () => setState(() {
                    if (!multi) {
                      q.correct = o;
                    } else if (!q.correctSet.remove(o)) {
                      q.correctSet.add(o);
                    }
                  }),
                ),
                Expanded(
                  child: TextField(
                    controller: q.options[o],
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'اختيار ${toArabicDigits(o + 1)}',
                    ),
                  ),
                ),
                if (q.options.length > q.minOptions)
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => q.removeOption(o)),
                  ),
              ],
            ),
          if (q.options.length < q.maxOptions)
            _addButton(
              'اختيار آخر',
              () => setState(() => q.options.add(TextEditingController())),
            ),
        ];
    }
  }
}
