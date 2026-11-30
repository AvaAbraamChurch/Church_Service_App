import 'package:church/core/models/curriculum/weekly_lesson_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/weekly_lessons_repository.dart';
import 'package:church/core/services/daily_progress_service.dart';
import 'package:church/core/services/lesson_progress_service.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/Hymns/hymn_video_player.dart';

import '../Home/stitch_widgets.dart';
import 'lesson_quiz_screen.dart';

PreferredSizeWidget _stitchAppBar(String title, {String? subtitle}) =>
    PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: AppBar(
        backgroundColor: const Color(0xCC00222A),
        foregroundColor: Colors.white,
        elevation: 0,
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Alexandria',
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                style: const TextStyle(
                  fontFamily: 'Alexandria',
                  fontSize: 11,
                  color: Stitch.inkMuted,
                ),
              ),
          ],
        ),
      ),
    );

/// Stitch `_9`: the class's term journey — week timeline, overall progress
/// and the published lessons with each one's status.
class ChildLessonsScreen extends StatefulWidget {
  final UserModel user;
  final WeeklyLessonsRepository? repository;
  final LessonProgressService? progress;

  const ChildLessonsScreen({
    super.key,
    required this.user,
    this.repository,
    this.progress,
  });

  @override
  State<ChildLessonsScreen> createState() => _ChildLessonsScreenState();
}

class _ChildLessonsScreenState extends State<ChildLessonsScreen> {
  late final WeeklyLessonsRepository _repo =
      widget.repository ?? WeeklyLessonsRepository();
  late final LessonProgressService _progress =
      widget.progress ?? LessonProgressService();
  late final Stream<List<WeeklyLessonModel>> _stream = _repo
      .watchPublishedLessonsByClass(widget.user.userClass.trim());

  final Map<String, LessonProgress> _p = {};
  int _loadedFor = -1;

  Future<void> _load(List<WeeklyLessonModel> lessons) async {
    for (final l in lessons) {
      _p[l.id ?? ''] = await _progress.progressOf(widget.user.id, l);
    }
    if (mounted) setState(() {});
  }

  Future<void> _open(WeeklyLessonModel l, List<WeeklyLessonModel> all) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChildLessonDetailScreen(
          lesson: l,
          user: widget.user,
          progress: _progress,
          weekNumber: all.length - all.indexOf(l),
        ),
      ),
    );
    _load(all);
  }

  @override
  Widget build(BuildContext context) {
    final className = widget.user.userClass.trim();
    return StitchScaffold(
      appBar: _stitchAppBar('مدارس الأحد', subtitle: className),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: className.isEmpty
            ? _message(Icons.menu_book_outlined, 'لم يتم تعيين فصلك بعد')
            : StreamBuilder<List<WeeklyLessonModel>>(
                stream: _stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _message(
                      Icons.error_outline,
                      'حدث خطأ في تحميل الدروس',
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final lessons = snapshot.data!; // newest first
                  if (lessons.isEmpty) {
                    return _message(
                      Icons.auto_stories_outlined,
                      'لا توجد دروس متاحة حالياً',
                      sub: 'سيتم إضافة دروس جديدة قريباً',
                    );
                  }
                  if (_loadedFor != lessons.length) {
                    _loadedFor = lessons.length;
                    _load(lessons);
                  }
                  return _body(lessons);
                },
              ),
      ),
    );
  }

  Widget _body(List<WeeklyLessonModel> lessons) {
    final ordered = lessons.reversed.toList(); // oldest → newest = week 1..n
    final done = ordered.where((l) => _p[l.id ?? '']?.complete ?? false).length;
    final overall = ordered.isEmpty
        ? 0.0
        : ordered.fold<double>(
                0,
                (a, l) => a + (_p[l.id ?? '']?.fraction ?? 0),
              ) /
              ordered.length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StitchCard(
          key: const Key('lessons-journey'),
          highlighted: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'رحلة النور',
                style: TextStyle(color: Stitch.gold, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                'الأسبوع ${ordered.length} • ${(overall * 100).round()}% مكتمل',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                done == ordered.length
                    ? 'أحسنت يا بطل! خلّصت كل الدروس 🎉'
                    : 'أحسنت يا بطل! استمر في التقدم',
                style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              StitchProgress(
                value: overall,
                label: 'الدروس المكتملة',
                trailing: '$done / ${ordered.length}',
                color: Stitch.gold,
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 70,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: ordered.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => _weekDot(i, ordered),
                ),
              ),
            ],
          ),
        ),
        const StitchHeading('دروس الفصل'),
        for (final l in lessons) _lessonTile(l, lessons),
      ],
    );
  }

  Widget _weekDot(int i, List<WeeklyLessonModel> ordered) {
    final l = ordered[i];
    final p = _p[l.id ?? ''];
    final complete = p?.complete ?? false;
    final current = i == ordered.length - 1;
    return InkWell(
      onTap: () => _open(l, ordered.reversed.toList()),
      borderRadius: BorderRadius.circular(14),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: complete
                  ? Stitch.teal
                  : current
                  ? Stitch.gold
                  : Colors.white.withValues(alpha: 0.08),
              border: current
                  ? Border.all(color: Colors.white, width: 2)
                  : null,
            ),
            child: Icon(
              complete
                  ? Icons.check_rounded
                  : current
                  ? Icons.star_rounded
                  : Icons.circle_outlined,
              color: complete || current ? Colors.white : Stitch.inkMuted,
              size: 20,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'أسبوع ${i + 1}',
            style: const TextStyle(color: Stitch.inkMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _lessonTile(WeeklyLessonModel l, List<WeeklyLessonModel> all) {
    final p = _p[l.id ?? ''];
    final pct = ((p?.fraction ?? 0) * 100).round();
    final (label, color, icon) = (p?.complete ?? false)
        ? ('تم', Stitch.mint, Icons.check_circle_rounded)
        : pct > 0
        ? ('بدأته', Stitch.gold, Icons.auto_awesome)
        : ('جديد', Stitch.aqua, Icons.bolt_rounded);
    return StitchCard(
      key: Key('lesson-${l.id}'),
      onTap: () => _open(l, all),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StitchPill(label, color: color),
                const SizedBox(height: 6),
                Text(
                  l.title.isEmpty ? 'درس' : l.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  'قصة • ${readingMinutes(l.story)} دقائق'
                  '${l.quiz.isEmpty ? '' : ' • ${l.quiz.length} أسئلة'}',
                  style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            '$pct%',
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _message(IconData icon, String text, {String? sub}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: Colors.white70),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
          if (sub != null) ...[
            const SizedBox(height: 8),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Stitch `_10`: one lesson — story, golden verse with memorisation steps,
/// "what we learn" and the practice quiz.
class ChildLessonDetailScreen extends StatefulWidget {
  final WeeklyLessonModel lesson;

  /// When given, reading/quiz/verse progress is remembered for this child.
  final UserModel? user;
  final LessonProgressService? progress;
  final DailyProgressService? daily;
  final int? weekNumber;

  /// Builds the player for the lesson video (tests pass a fake).
  final Widget Function(String url)? videoBuilder;

  const ChildLessonDetailScreen({
    super.key,
    required this.lesson,
    this.user,
    this.progress,
    this.daily,
    this.weekNumber,
    this.videoBuilder,
  });

  @override
  State<ChildLessonDetailScreen> createState() =>
      _ChildLessonDetailScreenState();
}

class _ChildLessonDetailScreenState extends State<ChildLessonDetailScreen> {
  late final LessonProgressService _progress =
      widget.progress ?? LessonProgressService();
  late final DailyProgressService _daily =
      widget.daily ?? DailyProgressService();
  LessonProgress? _p;
  int _verseSteps = 0;

  WeeklyLessonModel get _l => widget.lesson;
  String get _uid => widget.user?.id ?? '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (_uid.isEmpty) return;
    await _progress.markRead(_uid, _l.id ?? '');
    final p = await _progress.progressOf(_uid, _l);
    final v = await _daily.verseSteps(_uid, _l.id ?? '');
    if (mounted) {
      setState(() {
        _p = p;
        _verseSteps = v;
      });
    }
  }

  Future<void> _quiz() async {
    final score = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => LessonQuizScreen(lesson: _l)),
    );
    if (score != null && _uid.isNotEmpty) {
      await _progress.saveQuiz(_uid, _l.id ?? '', score);
      final p = await _progress.progressOf(_uid, _l);
      if (mounted) setState(() => _p = p);
    }
  }

  Future<void> _nextVerseStep() async {
    if (_uid.isEmpty || _verseSteps >= 3) return;
    final n = _verseSteps + 1;
    setState(() => _verseSteps = n);
    await _daily.setVerseSteps(_uid, _l.id ?? '', n);
  }

  @override
  Widget build(BuildContext context) {
    final paragraphs = _l.story
        .split(RegExp(r'\n\s*\n|\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return StitchScaffold(
      appBar: _stitchAppBar(
        'درس الأسبوع',
        subtitle: widget.weekNumber == null
            ? null
            : 'الأسبوع ${widget.weekNumber}',
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          key: const Key('lesson-detail'),
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _l.title.isEmpty ? 'درس' : _l.title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StitchPill(
                  '${readingMinutes(_l.story)} دقائق للقراءة',
                  icon: Icons.schedule,
                ),
                if (_l.quiz.isNotEmpty)
                  StitchPill(
                    '${_l.quiz.length} أسئلة',
                    icon: Icons.quiz_outlined,
                    color: Stitch.gold,
                  ),
                if (_p?.quizDone ?? false)
                  StitchPill(
                    'أفضل نتيجة ${_p!.bestScore}/${_l.quiz.length}',
                    icon: Icons.emoji_events_outlined,
                    color: Stitch.mint,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if ((_l.videoUrl ?? '').isNotEmpty)
              StitchCard(
                key: const Key('lesson-video'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.play_circle_rounded, color: Stitch.gold),
                        SizedBox(width: 8),
                        Text(
                          'فيديو الدرس',
                          style: TextStyle(
                            color: Stitch.gold,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    (widget.videoBuilder ??
                        (url) => HymnVideoPlayer(url: url))(_l.videoUrl!),
                  ],
                ),
              ),
            if (paragraphs.isNotEmpty)
              StitchCard(
                key: const Key('lesson-story'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.wb_sunny_rounded, color: Stitch.gold),
                        SizedBox(width: 8),
                        Text(
                          'القصة',
                          style: TextStyle(
                            color: Stitch.gold,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final para in paragraphs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          para,
                          style: const TextStyle(
                            color: Stitch.ink,
                            fontSize: 16,
                            height: 1.9,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (_l.verseText.trim().isNotEmpty) _verseCard(),
            if (_l.discussionQuestions.isNotEmpty) _learnCard(),
            if (_l.quiz.isNotEmpty) ...[
              const SizedBox(height: 4),
              StitchButton(
                key: const Key('lesson-quiz-start'),
                label: (_p?.quizDone ?? false)
                    ? 'حاول تاني في الاختبار'
                    : 'ابدأ الاختبار (${_l.quiz.length} أسئلة)',
                icon: Icons.emoji_events_rounded,
                gold: true,
                onPressed: _quiz,
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _verseCard() => StitchCard(
    key: const Key('lesson-verse'),
    highlighted: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.hotel_class_rounded, color: Stitch.gold),
            SizedBox(width: 8),
            Text(
              'آية الحفظ الذهبية',
              style: TextStyle(color: Stitch.gold, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '«${_l.verseText.trim()}»',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
            height: 1.7,
          ),
        ),
        if ((_l.verseReference ?? '').isNotEmpty)
          Text(
            _l.verseReference!,
            style: const TextStyle(color: Stitch.gold, fontSize: 13),
          ),
        if (_uid.isNotEmpty) ...[
          const SizedBox(height: 12),
          StitchProgress(
            value: _verseSteps / 3,
            label: const [
              'لسه',
              'قريتها',
              'حفظتها',
              'سمّعتها للخادم',
            ][_verseSteps.clamp(0, 3)],
            trailing: '$_verseSteps / 3',
            color: Stitch.gold,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('lesson-verse-practice'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Stitch.gold,
              side: BorderSide(color: Stitch.gold.withValues(alpha: 0.6)),
            ),
            onPressed: _verseSteps >= 3 ? null : _nextVerseStep,
            icon: const Icon(Icons.psychology_rounded),
            label: Text(
              _verseSteps >= 3
                  ? 'برافو! حفظت الآية ✓'
                  : const [
                      'قريت الآية',
                      'حفظتها',
                      'سمّعتها للخادم',
                    ][_verseSteps],
            ),
          ),
        ],
      ],
    ),
  );

  Widget _learnCard() => StitchCard(
    key: const Key('lesson-learn'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.diamond_rounded, color: Stitch.aqua),
            SizedBox(width: 8),
            Text(
              'ماذا نتعلم؟',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final (i, q) in _l.discussionQuestions.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  const [
                    Icons.favorite_rounded,
                    Icons.church_rounded,
                    Icons.hearing_rounded,
                    Icons.lightbulb_rounded,
                  ][i % 4],
                  color: Stitch.aqua,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    q.text,
                    style: const TextStyle(
                      color: Stitch.ink,
                      fontSize: 14,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
