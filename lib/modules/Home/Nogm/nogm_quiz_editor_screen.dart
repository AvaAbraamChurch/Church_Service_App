import 'dart:async';

import 'package:flutter/material.dart';
import 'package:church/core/services/nogm_notifier.dart';

import 'nogm_style.dart';

import '../../../core/models/bible/bible_quiz_model.dart';
import '../../../core/models/nogm/nogm_models.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/nogm_quiz_repository.dart';
import '../../../core/styles/colors.dart';

class _QDraft {
  BibleQuizQuestionType type;
  final TextEditingController text;
  final List<TextEditingController> options;
  int correct = 0;

  _QDraft({
    this.type = BibleQuizQuestionType.single,
    String text = '',
    List<String>? options,
  }) : text = TextEditingController(text: text),
       options = [
         for (final o in options ?? ['', '']) TextEditingController(text: o),
       ];

  void dispose() {
    text.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

/// Creates or edits a weekly competition of «نجم الميلاد». Pops with the
/// quiz id on save. Supports single-choice and true/false questions (the
/// server grades every Bible-quiz type, the editor offers the two that suit
/// a timed children's round).
class NogmQuizEditorScreen extends StatefulWidget {
  final UserModel host;
  final NogmSeason season;
  final NogmQuizModel? quiz;
  final NogmQuizRepository? repository;
  final NogmNotifier? notifier;

  const NogmQuizEditorScreen({
    super.key,
    required this.host,
    required this.season,
    this.quiz,
    this.repository,
    this.notifier,
  });

  @override
  State<NogmQuizEditorScreen> createState() => _NogmQuizEditorScreenState();
}

class _NogmQuizEditorScreenState extends State<NogmQuizEditorScreen> {
  late final NogmQuizRepository _repo =
      widget.repository ?? NogmQuizRepository();
  final _title = TextEditingController();
  final _week = TextEditingController(text: '1');
  final _classes = TextEditingController();
  final _duration = TextEditingController(text: '90');
  final _stars = TextEditingController(text: '20');
  final _coupons = TextEditingController(text: '10');
  final _bonus = TextEditingController(text: '20');
  final List<_QDraft> _questions = [_QDraft()];
  late DateTime _opens;
  late DateTime _closes;
  bool _saving = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _opens = DateTime(now.year, now.month, now.day);
    _closes = DateTime(now.year, now.month, now.day + 7, 23, 59);
    final q = widget.quiz;
    if (q != null) {
      _title.text = q.title;
      _week.text = '${q.week}';
      _classes.text = q.targetClasses.join('، ');
      _duration.text = '${q.durationSec}';
      _stars.text = '${q.baseStars}';
      _coupons.text = '${q.baseCoupons}';
      _bonus.text = '${q.firstBonusPercent}';
      _opens = q.opensAt ?? _opens;
      _closes = q.closesAt ?? _closes;
      _questions
        ..clear()
        ..addAll([
          for (final e in q.questions)
            _QDraft(type: e.type, text: e.text, options: e.options),
        ]);
      _loading = true;
      _repo
          .getAnswers(q.id)
          .then((a) {
            if (!mounted) return;
            setState(() {
              for (var i = 0; i < _questions.length && i < a.length; i++) {
                _questions[i].correct = int.tryParse(a[i]) ?? 0;
              }
              _loading = false;
            });
          })
          .catchError((_) {
            if (mounted) setState(() => _loading = false);
          });
    }
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _week,
      _classes,
      _duration,
      _stars,
      _coupons,
      _bonus,
    ]) {
      c.dispose();
    }
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  int _n(TextEditingController c, [int d = 0]) =>
      int.tryParse(c.text.trim()) ?? d;

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pickDate(bool opens) async {
    final cur = opens ? _opens : _closes;
    final d = await showDatePicker(
      context: context,
      initialDate: cur,
      firstDate: DateTime(2024),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() {
      if (opens) {
        _opens = DateTime(d.year, d.month, d.day);
      } else {
        _closes = DateTime(d.year, d.month, d.day, 23, 59);
      }
    });
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return _snack('اكتب عنوان المسابقة');
    if (_questions.isEmpty) return _snack('ضيف سؤال واحد على الأقل');
    final questions = <BibleQuizQuestion>[];
    final answers = <String>[];
    for (final q in _questions) {
      if (q.text.text.trim().isEmpty) return _snack('في سؤال من غير نص');
      final opts = q.type == BibleQuizQuestionType.trueFalse
          ? BibleQuizQuestion.trueFalseOptions
          : [for (final o in q.options) o.text.trim()];
      if (opts.any((o) => o.isEmpty) || opts.length < 2) {
        return _snack('كمّل اختيارات كل الأسئلة');
      }
      if (q.correct < 0 || q.correct >= opts.length) {
        return _snack('حدد الإجابة الصح لكل سؤال');
      }
      questions.add(
        BibleQuizQuestion(
          type: q.type,
          text: q.text.text.trim(),
          options: List.of(opts),
        ),
      );
      answers.add('${q.correct}');
    }
    if (_n(_duration) < 10) return _snack('مدة المسابقة 10 ثواني على الأقل');
    if (!_closes.isAfter(_opens))
      return _snack('تاريخ الإغلاق لازم يكون بعد الفتح');

    final classes = _classes.text
        .split(RegExp('[,،]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    setState(() => _saving = true);
    try {
      final String id;
      if (widget.quiz == null) {
        id = await _repo.createQuiz(
          host: widget.host,
          seasonId: widget.season.id,
          week: _n(_week, 1),
          title: _title.text.trim(),
          targetClasses: classes,
          questions: questions,
          answers: answers,
          opensAt: _opens,
          closesAt: _closes,
          durationSec: _n(_duration, 90),
          baseStars: _n(_stars),
          baseCoupons: _n(_coupons),
          firstBonusPercent: _n(_bonus),
        );
      } else {
        id = widget.quiz!.id;
        await _repo.updateQuiz(
          quizId: id,
          seasonId: widget.season.id,
          week: _n(_week, 1),
          title: _title.text.trim(),
          targetClasses: classes,
          questions: questions,
          answers: answers,
          opensAt: _opens,
          closesAt: _closes,
          durationSec: _n(_duration, 90),
          baseStars: _n(_stars),
          baseCoupons: _n(_coupons),
          firstBonusPercent: _n(_bonus),
        );
      }
      if (widget.quiz == null) {
        final m = NogmNotifier.quizMessage(
          title: _title.text.trim(),
          opensAt: _opens,
        );
        unawaited(
          (widget.notifier ?? NogmNotifier()).notifyChildren(
            title: m.title,
            body: m.body,
            classes: classes,
          ),
        );
      }
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack('تعذر الحفظ، جرّب تاني');
      }
    }
  }

  Widget _num(String label, TextEditingController c) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: TextField(
        controller: c,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return NogmScaffold(
      title: widget.quiz == null ? 'مسابقة جديدة' : 'تعديل المسابقة',
      subtitle: 'إدارة المسابقات • مسار نجم الميلاد',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                NogmHero(
                  kicker: 'مسار نجم الميلاد',
                  title: _title.text.isEmpty ? 'مسابقة جديدة' : _title.text,
                ),
                NogmSection(
                  icon: Icons.tune_rounded,
                  title: 'إعدادات المسابقة والجدولة',
                  children: [
                    TextField(
                      key: const Key('nogm-quiz-title'),
                      controller: _title,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'عنوان المسابقة',
                        helperText: 'يظهر للأطفال في التطبيق',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _classes,
                      decoration: const InputDecoration(
                        labelText: 'الفصول (مفصولة بفاصلة — فاضي = الكل)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [_num('الأسبوع', _week)]),
                    const SizedBox(height: 8),
                    _dateRow(
                      Icons.event_available_rounded,
                      'موعد الفتح وبدء الإتاحة',
                      _opens,
                      true,
                    ),
                    const SizedBox(height: 8),
                    _dateRow(
                      Icons.event_busy_rounded,
                      'موعد الإغلاق النهائي',
                      _closes,
                      false,
                    ),
                  ],
                ),
                NogmSection(
                  icon: Icons.workspace_premium_rounded,
                  gradient: nogmGold,
                  title: 'قواعد المسابقة ومكافآت النجوم',
                  featured: true,
                  children: [
                    Row(
                      children: [
                        _num('المدة بالثواني', _duration),
                        _num('النجوم', _stars),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _num('الكوبونات', _coupons),
                        _num('بونص الأول %', _bonus),
                      ],
                    ),
                  ],
                ),
                NogmSection(
                  icon: Icons.quiz_rounded,
                  title: 'أسئلة المسابقة (${_questions.length})',
                  subtitle: 'اختيار من متعدد أو صح/غلط',
                  trailing: NogmAddPill(
                    key: const Key('nogm-add-question'),
                    label: 'سؤال',
                    gold: true,
                    onTap: () => setState(() => _questions.add(_QDraft())),
                  ),
                  children: [
                    for (var i = 0; i < _questions.length; i++)
                      _questionCard(i),
                  ],
                ),
                NogmGradientButton(
                  key: const Key('nogm-quiz-save'),
                  icon: Icons.star_rounded,
                  label: _saving ? 'جاري الحفظ…' : 'حفظ ونشر المسابقة',
                  onPressed: _saving ? null : _save,
                ),
                const SizedBox(height: 16),
              ],
            ),
    );
  }

  Widget _dateRow(IconData icon, String label, DateTime d, bool opens) =>
      Material(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _pickDate(opens),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(icon, color: AppColors.accent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: AppColors.textOnDarkMuted,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        '${opens ? 'تفتح' : 'تقفل'}: ${_fmt(d)}',
                        style: const TextStyle(
                          color: AppColors.textOnDark,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 16,
                  color: AppColors.textOnDarkMuted,
                ),
              ],
            ),
          ),
        ),
      );

  String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';

  Widget _questionCard(int i) {
    final q = _questions[i];
    final tf = q.type == BibleQuizQuestionType.trueFalse;
    final labels = tf ? BibleQuizQuestion.trueFalseOptions : null;
    final count = tf ? 2 : q.options.length;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD3A34E).withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      color: Color(0xFFD3A34E),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'سؤال ${i + 1}',
                  style: const TextStyle(color: AppColors.textOnDark),
                ),
                const Spacer(),
                DropdownButton<BibleQuizQuestionType>(
                  value: q.type,
                  dropdownColor: AppColors.surface,
                  items: const [
                    DropdownMenuItem(
                      value: BibleQuizQuestionType.single,
                      child: Text('اختيار من متعدد'),
                    ),
                    DropdownMenuItem(
                      value: BibleQuizQuestionType.trueFalse,
                      child: Text('صح أو غلط'),
                    ),
                  ],
                  onChanged: (v) => setState(() {
                    q.type = v ?? q.type;
                    q.correct = 0;
                  }),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _questions.length == 1
                      ? null
                      : () => setState(() => _questions.removeAt(i).dispose()),
                ),
              ],
            ),
            TextField(
              controller: q.text,
              decoration: const InputDecoration(labelText: 'نص السؤال'),
            ),
            Column(
              children: [
                for (var o = 0; o < count; o++)
                  Row(
                    children: [
                      IconButton(
                        key: Key('nogm-correct-$i-$o'),
                        tooltip: 'الإجابة الصح',
                        icon: Icon(
                          q.correct == o
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: q.correct == o
                              ? AppColors.success
                              : AppColors.textOnDarkMuted,
                        ),
                        onPressed: () => setState(() => q.correct = o),
                      ),
                      Expanded(
                        child: tf
                            ? Text(
                                labels![o],
                                style: const TextStyle(
                                  color: AppColors.textOnDark,
                                ),
                              )
                            : TextField(
                                controller: q.options[o],
                                decoration: InputDecoration(
                                  labelText: 'اختيار ${o + 1}',
                                ),
                              ),
                      ),
                    ],
                  ),
              ],
            ),
            if (!tf && q.options.length < 5)
              TextButton(
                onPressed: () =>
                    setState(() => q.options.add(TextEditingController())),
                child: const Text('إضافة اختيار'),
              ),
          ],
        ),
      ),
    );
  }
}
