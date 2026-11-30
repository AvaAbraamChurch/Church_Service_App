import 'package:flutter/material.dart';

import '../../core/models/curriculum/weekly_lesson_model.dart';
import '../../core/models/home/home_content.dart';
import '../../core/models/hymn_model.dart';
import '../../core/models/user/user_model.dart';
import '../../core/repositories/nogm_repository.dart';
import '../../core/repositories/weekly_lessons_repository.dart';
import '../../core/services/active_family.dart';
import '../../core/services/daily_progress_service.dart';
import '../../core/services/hymns_service.dart';
import '../../core/utils/service_enum.dart';
import '../../core/utils/userType_enum.dart';
import '../../layout/home_layout.dart';
import '../../shared/avatar_display_widget.dart';
import '../../shared/widgets.dart';
import '../Curriculum/child_lessons_screen.dart';
import '../Curriculum/weekly_lessons_screen.dart';
import '../Notifications/notifications_screen.dart';
import 'Bible/bible_home_screen.dart';
import 'Hymns/hymns_screen.dart';
import 'Liturgy/liturgy_screen.dart';
import 'Nogm/nogm_admin_screen.dart';
import 'Nogm/nogm_home_screen.dart';
import 'Nogm/nogm_season_gate.dart';
import 'family_switcher.dart';
import 'stitch_widgets.dart';

/// Stitch home (`_1`): greeting, streak + coupons, today's note, verse of the
/// week, quick stations, this week's lesson, hymn of the week and the daily
/// challenge. Staff get an edit button for the shared content.
class HomeDashboard extends StatefulWidget {
  final UserModel user;
  final VoidCallback onMenu;
  final HomeContentRepository? contentRepository;
  final WeeklyLessonsRepository? lessonsRepository;
  final DailyProgressService? progress;
  final Future<HymnModel?> Function(String id)? loadHymn;
  final Stream<List<HymnModel>> Function()? allHymns;
  final NogmRepository? nogmRepository;

  /// Overrides "now" for the greeting (tests).
  final DateTime Function()? clock;

  const HomeDashboard({
    super.key,
    required this.user,
    required this.onMenu,
    this.contentRepository,
    this.lessonsRepository,
    this.progress,
    this.loadHymn,
    this.allHymns,
    this.nogmRepository,
    this.clock,
  });

  static bool isStaff(UserModel u) =>
      u.isAdmin ||
      u.userType == UserType.priest ||
      u.userType == UserType.superServant ||
      u.userType == UserType.servant;

  static String greeting(DateTime now) =>
      now.hour < 12 ? 'صباح الخير' : 'مساء الخير';

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  late final HomeContentRepository _content =
      widget.contentRepository ?? HomeContentRepository();
  late final WeeklyLessonsRepository _lessons =
      widget.lessonsRepository ?? WeeklyLessonsRepository();
  late final DailyProgressService _progress =
      widget.progress ?? DailyProgressService();
  late final Future<HymnModel?> Function(String) _loadHymn =
      widget.loadHymn ?? HymnsService().getHymnById;

  late final Stream<HomeContent> _contentStream = _content.watch();
  late final Stream<List<WeeklyLessonModel>> _lessonStream = _lessons
      .watchPublishedLessonsByClass(widget.user.userClass);

  int _streak = 0;
  bool _challengeDone = false;
  final Map<String, int> _verseSteps = {};
  String? _hymnId;
  Future<HymnModel?>? _hymn;

  UserModel get _u => widget.user;
  bool get _staff => HomeDashboard.isStaff(_u);

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  Future<void> _loadLocal() async {
    final s = await _progress.touchStreak(_u.id);
    final c = await _progress.challengeDone(_u.id);
    if (!mounted) return;
    setState(() {
      _streak = s;
      _challengeDone = c;
    });
  }

  Future<int> _stepsFor(String lessonId) async {
    if (_verseSteps.containsKey(lessonId)) return _verseSteps[lessonId]!;
    final v = await _progress.verseSteps(_u.id, lessonId);
    _verseSteps[lessonId] = v;
    return v;
  }

  void _go(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _openLessons() => _go(
    _staff ? WeeklyLessonsScreen(user: _u) : ChildLessonsScreen(user: _u),
  );

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    return StreamBuilder<HomeContent>(
      stream: _contentStream,
      builder: (context, cs) {
        final content = cs.data ?? const HomeContent();
        if (content.hymnOfWeekId != _hymnId) {
          _hymnId = content.hymnOfWeekId;
          _hymn = _hymnId!.isEmpty ? null : _loadHymn(_hymnId!);
        }
        return StreamBuilder<List<WeeklyLessonModel>>(
          stream: _lessonStream,
          builder: (context, ls) {
            final lesson = (ls.data?.isNotEmpty ?? false)
                ? ls.data!.first
                : null;
            return ListView(
              key: const Key('home-dashboard'),
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.of(context).padding.top + 8,
                16,
                32,
              ),
              children: [
                _topBar(),
                const SizedBox(height: 16),
                _greeting(now),
                const SizedBox(height: 16),
                _stats(),
                const SizedBox(height: 16),
                if (content.todayNote.isNotEmpty) _todayNote(content),
                if (lesson != null && lesson.verseText.trim().isNotEmpty)
                  _verseCard(lesson),
                _stationsHeading(),
                _stations(),
                const SizedBox(height: 20),
                if (lesson != null)
                  _lessonCard(lesson)
                else if (_staff)
                  _emptyLessonCard(),
                if (_hymn != null) _hymnCard(),
                if (content.dailyChallenge.isNotEmpty)
                  _challengeCard(content.dailyChallenge),
                if (_staff) _editContentButton(content),
              ],
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------- header

  Widget _topBar() => Row(
    children: [
      _roundIcon(Icons.menu_rounded, widget.onMenu, key: 'home-menu'),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _u.serviceType.displayName,
              style: const TextStyle(color: Stitch.gold, fontSize: 12),
            ),
            const Text(
              'Ⲛⲉⲛϣⲏⲣⲓ ⲙ̀ⲡⲟⲩⲣⲟ',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
      ),
      _roundIcon(
        Icons.notifications_none_rounded,
        () => _go(const NotificationsScreen()),
        key: 'home-bell',
      ),
    ],
  );

  Widget _roundIcon(IconData icon, VoidCallback onTap, {required String key}) =>
      Material(
        color: Stitch.card,
        shape: const CircleBorder(),
        child: InkWell(
          key: Key(key),
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, color: Colors.white),
          ),
        ),
      );

  Widget _greeting(DateTime now) {
    final first = _u.fullName.trim().split(RegExp(r'\s+')).first;
    return Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            AvatarDisplayWidget(
              user: _u,
              imageUrl: _u.profileImageUrl,
              name: _u.fullName,
              size: 62,
              showBorder: true,
              borderColor: Stitch.gold,
            ),
            Positioned(
              bottom: -8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                decoration: BoxDecoration(
                  color: Stitch.teal,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _u.userType.label,
                  style: const TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${HomeDashboard.greeting(now)} يا $first ✝️',
                key: const Key('home-greeting'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              if (ActiveFamily.hasSeveral(_u))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FamilySwitcherChip(
                    user: _u,
                    onSwitched: (c) => navigateAndFinish(
                      context,
                      HomeLayout(
                        userId: _u.id,
                        userType: _u.userType,
                        userClass: c,
                        gender: _u.gender,
                      ),
                    ),
                  ),
                )
              else
                Text(
                  [
                    if (_u.userClass.isNotEmpty) _u.userClass,
                    _u.serviceType.displayName,
                  ].join(' • '),
                  style: const TextStyle(color: Stitch.inkMuted, fontSize: 13),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stats() => Row(
    children: [
      Expanded(
        child: StitchStatChip(
          key: const Key('home-streak'),
          icon: Icons.local_fire_department_rounded,
          color: const Color(0xFFFF8A3D),
          value: '$_streak ${_streak == 1 ? 'يوم' : 'أيام'} التزام',
          label: 'افتح التطبيق كل يوم',
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: StitchStatChip(
          key: const Key('home-coupons'),
          icon: Icons.stars_rounded,
          value: '${_u.couponPoints} كوبون',
          label: 'رصيد الهدايا',
        ),
      ),
    ],
  );

  Widget _todayNote(HomeContent c) => StitchCard(
    key: const Key('home-today-note'),
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Stitch.teal.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.calendar_month_rounded, color: Stitch.aqua),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StitchPill('طقس اليوم', color: Stitch.mint, dot: true),
              const SizedBox(height: 4),
              Text(
                c.todayNote,
                style: const TextStyle(color: Stitch.ink, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  // ---------------------------------------------------------------- verse

  static const _steps = ['قريتها', 'حفظتها', 'سمّعتها للخادم'];

  Widget _verseCard(WeeklyLessonModel l) => FutureBuilder<int>(
    future: _stepsFor(l.id ?? ''),
    builder: (context, snap) {
      final done = _verseSteps[l.id ?? ''] ?? snap.data ?? 0;
      return StitchCard(
        key: const Key('home-verse'),
        highlighted: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_rounded, color: Stitch.gold, size: 20),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'آية الأسبوع الذهبية',
                    style: TextStyle(
                      color: Stitch.gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '«${l.verseText.trim()}»',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                height: 1.6,
              ),
            ),
            if ((l.verseReference ?? '').isNotEmpty)
              Text(
                '(${l.verseReference})',
                style: const TextStyle(color: Stitch.gold, fontSize: 13),
              ),
            const SizedBox(height: 14),
            StitchProgress(
              value: done / 3,
              label: 'خطوات حفظ الآية',
              trailing: '${(done * 100 / 3).round()}%',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _steps.length; i++)
                  FilterChip(
                    key: Key('home-verse-step-$i'),
                    label: Text(_steps[i]),
                    selected: done > i,
                    showCheckmark: true,
                    checkmarkColor: Stitch.ground,
                    selectedColor: Stitch.gold,
                    backgroundColor: Colors.white.withValues(alpha: 0.06),
                    labelStyle: TextStyle(
                      color: done > i ? Stitch.ground : Stitch.ink,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                    side: BorderSide.none,
                    onSelected: (_) async {
                      final next = done > i ? i : i + 1;
                      setState(() => _verseSteps[l.id ?? ''] = next);
                      await _progress.setVerseSteps(_u.id, l.id ?? '', next);
                    },
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );

  // ------------------------------------------------------------- stations

  Widget _stationsHeading() => const StitchHeading('المحطات السريعة');

  Widget _stations() {
    final items = <Widget>[
      StitchStation(
        key: const Key('home-station-lessons'),
        icon: Icons.menu_book_rounded,
        label: 'مدارس الأحد',
        onTap: _openLessons,
      ),
      StitchStation(
        key: const Key('home-station-hymns'),
        icon: Icons.music_note_rounded,
        label: 'ألحان وتسبحة',
        onTap: () => _go(const HymnsScreen()),
      ),
      StitchStation(
        key: const Key('home-station-bible'),
        icon: Icons.auto_stories_rounded,
        label: 'الكتاب المقدس',
        onTap: () => _go(BibleHomeScreen(user: _u)),
      ),
      StitchStation(
        key: const Key('home-station-liturgy'),
        icon: Icons.church_rounded,
        label: 'القداس',
        color: const Color(0xFF7E57C2),
        onTap: () => _go(LiturgyScreen(user: _u)),
      ),
      if (NogmAdminScreen.canAdminister(_u))
        _nogmStation()
      else
        NogmSeasonGate(
          repository: widget.nogmRepository,
          builder: (_) => _nogmStation(),
        ),
    ];
    return Wrap(
      alignment: WrapAlignment.spaceAround,
      runSpacing: 16,
      children: [for (final w in items) SizedBox(width: 84, child: w)],
    );
  }

  Widget _nogmStation() => StitchStation(
    key: const Key('home-station-nogm'),
    icon: Icons.star_rounded,
    label: 'نجم الميلاد',
    color: const Color(0xFFC62828),
    onTap: () => _go(NogmHomeScreen(user: _u)),
  );

  // --------------------------------------------------------------- lesson

  Widget _lessonCard(WeeklyLessonModel l) => StitchCard(
    key: const Key('home-lesson'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const StitchPill('درس هذا الأسبوع', dot: true),
            const Spacer(),
            if (l.weekOf != null)
              Text(
                '${l.weekOf!.day}/${l.weekOf!.month}',
                style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          l.title.isEmpty ? 'درس الأسبوع' : l.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (l.story.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            l.story.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Stitch.inkMuted, fontSize: 13),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(Icons.quiz_outlined, color: Stitch.aqua, size: 18),
              const SizedBox(width: 6),
              Text(
                '${l.quiz.length} أسئلة',
                style: const TextStyle(color: Stitch.ink, fontSize: 12),
              ),
              const SizedBox(width: 16),
              const Icon(Icons.forum_outlined, color: Stitch.aqua, size: 18),
              const SizedBox(width: 6),
              Text(
                '${l.discussionQuestions.length} أسئلة تأمل',
                style: const TextStyle(color: Stitch.ink, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        StitchButton(
          key: const Key('home-lesson-open'),
          label: _staff ? 'إدارة دروس الفصل' : 'متابعة الدرس وحل الأسئلة',
          icon: Icons.arrow_back_rounded,
          onPressed: () => _staff
              ? _openLessons()
              : _go(ChildLessonDetailScreen(lesson: l, user: _u)),
        ),
      ],
    ),
  );

  Widget _emptyLessonCard() => StitchCard(
    key: const Key('home-lesson-empty'),
    onTap: _openLessons,
    child: const Row(
      children: [
        Icon(Icons.add_circle_outline, color: Stitch.aqua),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'مفيش درس منشور للفصل الأسبوع ده — اضغط لإضافة درس',
            style: TextStyle(color: Stitch.ink),
          ),
        ),
      ],
    ),
  );

  // ---------------------------------------------------------------- hymn

  Widget _hymnCard() => FutureBuilder<HymnModel?>(
    future: _hymn,
    builder: (context, snap) {
      final h = snap.data;
      if (h == null) return const SizedBox.shrink();
      return StitchCard(
        key: const Key('home-hymn'),
        onTap: () => _go(HymnsScreen(initialHymn: h)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.library_music_rounded, color: Stitch.gold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'لحن الأسبوع للحفظ',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if ((h.occasion ?? '').isNotEmpty)
                  StitchPill(h.occasion!, color: Stitch.mint),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: Stitch.teal,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'لحن: ${h.arabicTitle.isNotEmpty ? h.arabicTitle : h.title}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (h.copticTitle.isNotEmpty)
                          Text(
                            h.copticTitle,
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
            ),
          ],
        ),
      );
    },
  );

  // ------------------------------------------------------------ challenge

  Widget _challengeCard(String text) => StitchCard(
    key: const Key('home-challenge'),
    onTap: _toggleChallenge,
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Stitch.mint.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.favorite_border_rounded, color: Stitch.mint),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'تحدي المحبة اليومي ♥',
                style: TextStyle(
                  color: Stitch.mint,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                text,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  decoration: _challengeDone
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AnimatedContainer(
          key: const Key('home-challenge-check'),
          duration: const Duration(milliseconds: 200),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _challengeDone ? Stitch.mint : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Stitch.mint, width: 1.5),
          ),
          child: _challengeDone
              ? const Icon(Icons.check_rounded, color: Stitch.ground)
              : null,
        ),
      ],
    ),
  );

  Future<void> _toggleChallenge() async {
    final next = !_challengeDone;
    setState(() => _challengeDone = next);
    await _progress.setChallengeDone(_u.id, next);
  }

  // ---------------------------------------------------------- staff edit

  Widget _editContentButton(HomeContent c) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: OutlinedButton.icon(
      key: const Key('home-edit-content'),
      style: OutlinedButton.styleFrom(
        foregroundColor: Stitch.aqua,
        side: BorderSide(color: Stitch.aqua.withValues(alpha: 0.5)),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: const Icon(Icons.edit_note_rounded),
      label: const Text(
        'تعديل محتوى الرئيسية (طقس اليوم • لحن الأسبوع • التحدي)',
      ),
      onPressed: () => _editContent(c),
    ),
  );

  Future<void> _editContent(HomeContent c) async {
    final note = TextEditingController(text: c.todayNote);
    final challenge = TextEditingController(text: c.dailyChallenge);
    var hymnId = c.hymnOfWeekId;
    final hymns = (widget.allHymns ?? HymnsService().getAllHymns)();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF00222A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: StatefulBuilder(
            builder: (ctx, setSheet) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'محتوى الرئيسية للأطفال',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('home-edit-note'),
                    controller: note,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'طقس اليوم (مثلاً: نياحة القديس…)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('home-edit-challenge'),
                    controller: challenge,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'تحدي المحبة اليومي',
                    ),
                  ),
                  const SizedBox(height: 12),
                  StreamBuilder<List<HymnModel>>(
                    stream: hymns,
                    builder: (ctx, hs) {
                      final list = hs.data ?? const <HymnModel>[];
                      final valid = list.any((h) => h.id == hymnId);
                      return DropdownButtonFormField<String>(
                        key: const Key('home-edit-hymn'),
                        initialValue: valid ? hymnId : '',
                        dropdownColor: const Color(0xFF004D56),
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          labelText: 'لحن الأسبوع',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('بدون لحن'),
                          ),
                          for (final h in list)
                            DropdownMenuItem(
                              value: h.id,
                              child: Text(
                                h.arabicTitle.isNotEmpty
                                    ? h.arabicTitle
                                    : h.title,
                              ),
                            ),
                        ],
                        onChanged: (v) => setSheet(() => hymnId = v ?? ''),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  StitchButton(
                    key: const Key('home-edit-save'),
                    label: 'حفظ',
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      try {
        await _content.save(
          HomeContent(
            todayNote: note.text,
            dailyChallenge: challenge.text,
            hymnOfWeekId: hymnId,
          ),
          updatedBy: _u.id,
        );
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر الحفظ، جرّب تاني')),
          );
        }
      }
    }
    // The sheet's closing animation still paints the fields for a moment.
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      note.dispose();
      challenge.dispose();
    });
  }
}
