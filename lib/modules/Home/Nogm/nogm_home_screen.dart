import 'package:flutter/material.dart';

import '../../../core/models/nogm/nogm_models.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/nogm_quiz_repository.dart';
import '../../../core/repositories/nogm_repository.dart';
import '../../../core/styles/colors.dart';
import 'nogm_badge_unlocked_screen.dart';
import 'nogm_celebration_store.dart';
import 'nogm_leaderboard_screen.dart';
import 'nogm_style.dart';
import '../../../core/utils/userType_enum.dart';
import 'nogm_admin_screen.dart';
import 'nogm_path_widget.dart';
import 'nogm_quiz_take_screen.dart';
import 'nogm_servant_screen.dart';

/// Entry of «نجم الميلاد». Children see their journey to the star, the
/// coupons they will receive at the end of the season, their hymns, the
/// weekly competition and attendance. Staff get the marking screen, and
/// priests/admins also the admin screen.
class NogmHomeScreen extends StatefulWidget {
  final UserModel user;
  final NogmRepository? repository;
  final NogmQuizRepository? quizRepository;
  final DateTime Function()? now;
  final NogmCelebrationStore? celebrationStore;

  const NogmHomeScreen({
    super.key,
    required this.user,
    this.repository,
    this.quizRepository,
    this.now,
    this.celebrationStore,
  });

  @override
  State<NogmHomeScreen> createState() => _NogmHomeScreenState();
}

class _NogmHomeScreenState extends State<NogmHomeScreen> {
  late final NogmRepository _repo = widget.repository ?? NogmRepository();
  late final NogmQuizRepository _quizRepo =
      widget.quizRepository ?? NogmQuizRepository();
  late final Stream<NogmSeason?> _season = _repo.watchActiveSeason();

  bool get _isChild => widget.user.userType == UserType.child;

  @override
  Widget build(BuildContext context) {
    return NogmScaffold(
      title: 'نجم الميلاد ⭐',
      body: StreamBuilder<NogmSeason?>(
        stream: _season,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final season = snap.data;
          if (!_isChild) return _staffView(season);
          if (season == null) return _noSeason();
          return _ChildView(
            key: ValueKey('child-${season.id}'),
            user: widget.user,
            season: season,
            repo: _repo,
            quizRepo: _quizRepo,
            now: widget.now ?? DateTime.now,
            celebrationStore:
                widget.celebrationStore ?? const PrefsCelebrationStore(),
          );
        },
      ),
    );
  }

  Widget _noSeason() => const Padding(
    key: Key('nogm-no-season'),
    padding: EdgeInsets.all(16),
    child: NogmPlate(
      padding: EdgeInsets.all(24),
      child: Text(
        'موسم نجم الميلاد لسه ما بدأش — استنى الإعلان! ⭐',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.textOnDark, fontSize: 18),
      ),
    ),
  );

  Widget _staffView(NogmSeason? season) {
    Widget tile(
      Key key,
      IconData icon,
      String title,
      String sub,
      VoidCallback? onTap,
    ) => Card(
      child: ListTile(
        key: key,
        leading: NogmIconBox(
          icon: icon,
          gradient: key == const Key('nogm-open-admin')
              ? const [Color(0xFF9C27B0), Color(0xFFBA68C8)]
              : const [Color(0xFF4CAF50), Color(0xFF81C784)],
        ),
        title: Text(title, style: const TextStyle(color: AppColors.textOnDark)),
        subtitle: Text(
          sub,
          style: const TextStyle(color: AppColors.textOnDarkMuted),
        ),
        trailing: const Icon(Icons.chevron_left, color: AppColors.textOnDark),
        onTap: onTap,
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        tile(
          const Key('nogm-open-servant'),
          Icons.checklist_rounded,
          'تسجيل الألحان والحضور',
          season == null
              ? 'مفيش موسم مفعّل دلوقتي'
              : 'علّم على حفظ الألحان وحضور السهرات',
          season == null
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NogmServantScreen(
                      user: widget.user,
                      season: season,
                      repository: _repo,
                    ),
                  ),
                ),
        ),
        if (season != null)
          tile(
            const Key('nogm-open-leaderboard'),
            Icons.emoji_events_rounded,
            'ترتيب الأطفال',
            'مين الأقرب لنجم الميلاد',
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => NogmLeaderboardScreen(
                  user: widget.user,
                  season: season,
                  repository: _repo,
                ),
              ),
            ),
          ),
        if (NogmAdminScreen.canAdminister(widget.user))
          tile(
            const Key('nogm-open-admin'),
            Icons.admin_panel_settings_rounded,
            'إدارة نجم الميلاد',
            'الموسم، الألحان، المسابقات وصرف الكوبونات',
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => NogmAdminScreen(
                  user: widget.user,
                  repository: _repo,
                  quizRepository: _quizRepo,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ChildView extends StatefulWidget {
  final UserModel user;
  final NogmSeason season;
  final NogmRepository repo;
  final NogmQuizRepository quizRepo;
  final DateTime Function() now;
  final NogmCelebrationStore celebrationStore;

  const _ChildView({
    super.key,
    required this.user,
    required this.season,
    required this.repo,
    required this.quizRepo,
    required this.now,
    required this.celebrationStore,
  });

  @override
  State<_ChildView> createState() => _ChildViewState();
}

class _ChildViewState extends State<_ChildView> {
  int _tab = 0;
  late final Stream<NogmProgress?> _progress = widget.repo.watchProgress(
    widget.season.id,
    widget.user.id,
  );
  late final Stream<Set<String>> _done = widget.repo.watchRecordedItemIds(
    widget.season.id,
    widget.user.id,
  );
  late final Stream<List<NogmItem>> _hymns = widget.repo.watchHymns(
    widget.season.id,
  );
  late final Stream<List<NogmQuizModel>> _quizzes = widget.quizRepo
      .watchQuizzes(widget.season.id);
  late Stream<List<NogmItem>> _nights = _nightsStream();

  Stream<List<NogmItem>> _nightsStream() => widget.repo.watchNights(
    widget.season.id,
    includeEid: widget.season.eidAttendanceEnabled,
  );

  @override
  void didUpdateWidget(covariant _ChildView old) {
    super.didUpdateWidget(old);
    if (old.season.eidAttendanceEnabled != widget.season.eidAttendanceEnabled) {
      _nights = _nightsStream();
    }
  }

  bool _celebrationChecked = false;

  Future<void> _maybeCelebrate(NogmProgress p) async {
    if (_celebrationChecked) return;
    _celebrationChecked = true;
    final key = 'nogm_celebrated_${widget.season.id}_${widget.user.id}';
    if (await widget.celebrationStore.seen(key)) return;
    await widget.celebrationStore.markSeen(key);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => NogmBadgeUnlockedScreen(
          childName: widget.user.fullName.split(' ').first,
          starTarget: widget.season.starTarget,
          coupons: p.pendingCoupons,
          onDone: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StreamBuilder<NogmProgress?>(
          stream: _progress,
          builder: (context, snap) {
            final p = snap.data;
            if (p != null && p.starReached) _maybeCelebrate(p);
            final stars = p?.starPoints ?? 0;
            final target = widget.season.starTarget;
            final left = (target - stars).clamp(0, target);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NogmSection(
                  key: const Key('nogm-journey'),
                  icon: Icons.auto_awesome_rounded,
                  gradient: nogmGold,
                  featured: true,
                  title: 'رحلة المغارة إلى نجم المشرق',
                  subtitle:
                      'اجمع نجوم التسبيح لتنير طريق الرعاة والمجوس نحو المذود',
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'نجومك الروحية: $stars / $target',
                            style: const TextStyle(
                              color: AppColors.textOnDark,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          target == 0
                              ? ''
                              : '${(stars * 100 / target).clamp(0, 100).round()}%',
                          style: const TextStyle(
                            color: AppColors.accent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        minHeight: 8,
                        value: target == 0
                            ? 0
                            : (stars / target).clamp(0, 1).toDouble(),
                        color: AppColors.accent,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      p?.starReached == true
                          ? 'وصلت للنجمة! 🎉 وسام نجم الميلاد في بروفايلك'
                          : 'المرحلة الحالية: ${NogmPathWidget.currentLabel(stars, target)} • $left نجمة متبقية 🎯',
                      style: const TextStyle(
                        color: AppColors.textOnDarkMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                NogmSection(
                  icon: Icons.map_rounded,
                  title: 'مسار النجم المضيء',
                  children: [
                    NogmPathWidget(starPoints: stars, starTarget: target),
                  ],
                ),
                NogmSection(
                  key: const Key('nogm-coupons-line'),
                  icon: Icons.confirmation_number_rounded,
                  gradient: nogmGold,
                  title:
                      'كوبونات هتاخدها في آخر الموسم: ${p?.pendingCoupons ?? 0}',
                  subtitle: 'استبدلها بهدايا العيد من متجر الكنيسة!',
                  children: const [],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        NogmGlassSegments(
          items: const [
            (key: Key('nogm-tab-hymns'), label: 'الألحان'),
            (key: Key('nogm-tab-quiz'), label: 'مسابقة الأسبوع'),
            (key: Key('nogm-tab-attendance'), label: 'حضوري'),
          ],
          selected: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 8),
        NogmPlate(
          child: switch (_tab) {
            0 => _itemList(_hymns, 'لسه مفيش ألحان'),
            1 => _quizList(),
            _ => _itemList(_nights, 'لسه مفيش سهرات'),
          },
        ),
      ],
    );
  }

  Widget _itemList(
    Stream<List<NogmItem>> stream,
    String empty,
  ) => StreamBuilder<List<NogmItem>>(
    stream: stream,
    builder: (context, items) => StreamBuilder<Set<String>>(
      stream: _done,
      builder: (context, done) {
        final list = items.data ?? const <NogmItem>[];
        if (list.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              empty,
              style: const TextStyle(color: AppColors.textOnDarkMuted),
            ),
          );
        }
        final ids = done.data ?? const <String>{};
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'المهام',
                      style: const TextStyle(
                        color: AppColors.textOnDark,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  NogmStatusChip(
                    '${list.where((e) => ids.contains(e.id)).length} من ${list.length} مكتمل',
                  ),
                ],
              ),
            ),
            for (final it in list)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: NogmRow(
                  icon: it.kind == NogmItem.hymn
                      ? Icons.music_note_rounded
                      : it.kind == NogmItem.eid
                      ? Icons.church_rounded
                      : Icons.nightlight_round,
                  iconColor: ids.contains(it.id)
                      ? AppColors.success
                      : const Color(0xFF7FE6EC),
                  title: it.title,
                  subtitle: '${it.stars} نجوم ⭐ • ${it.coupons} كوبون 🎟️',
                  status: ids.contains(it.id)
                      ? NogmStatusChip(
                          'مكتمل ✓',
                          key: Key('nogm-done-${it.id}'),
                          color: AppColors.success,
                        )
                      : NogmStatusChip(
                          'لسه',
                          key: Key('nogm-todo-${it.id}'),
                          color: AppColors.textOnDarkMuted,
                        ),
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _quizList() => StreamBuilder<List<NogmQuizModel>>(
    stream: _quizzes,
    builder: (context, snap) {
      final cls = widget.user.userClass.trim();
      final list = [
        for (final q in snap.data ?? const <NogmQuizModel>[])
          if (q.targetClasses.isEmpty || q.targetClasses.contains(cls)) q,
      ];
      if (list.isEmpty) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'لسه مفيش مسابقات',
            style: TextStyle(color: AppColors.textOnDarkMuted),
          ),
        );
      }
      return Column(
        children: [
          for (final q in list)
            StreamBuilder<NogmQuizAttempt?>(
              stream: widget.quizRepo.watchMyAttempt(q.id, widget.user.id),
              builder: (context, att) {
                final a = att.data;
                final open = q.isOpen(widget.now());
                final done = a != null && a.submitted;
                return ListTile(
                  key: Key('nogm-quiz-${q.id}'),
                  leading: Icon(
                    done ? Icons.check_circle : Icons.timer_outlined,
                    color: done ? AppColors.success : AppColors.accent,
                  ),
                  title: Text(
                    'أسبوع ${q.week}: ${q.title}',
                    style: const TextStyle(color: AppColors.textOnDark),
                  ),
                  subtitle: Text(
                    done
                        ? '${a.correctCount} من ${a.total} — ${a.starsAwarded} نجمة'
                        : open
                        ? '${q.questions.length} سؤال · ${q.durationSec} ثانية'
                        : 'مقفولة دلوقتي',
                    style: const TextStyle(color: AppColors.textOnDarkMuted),
                  ),
                  onTap: (done || !open)
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => NogmQuizTakeScreen(
                              user: widget.user,
                              quiz: q,
                              repository: widget.quizRepo,
                            ),
                          ),
                        ),
                );
              },
            ),
        ],
      );
    },
  );
}
