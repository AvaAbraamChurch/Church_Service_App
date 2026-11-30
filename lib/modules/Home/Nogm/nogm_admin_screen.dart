import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/models/nogm/nogm_models.dart';
import '../../../core/services/nogm_notifier.dart';
import '../../../core/models/user/user_model.dart';
import '../../../core/repositories/nogm_quiz_repository.dart';
import '../../../core/repositories/nogm_repository.dart';
import '../../../core/styles/colors.dart';
import 'nogm_style.dart';
import '../../../core/utils/userType_enum.dart';
import 'nogm_quiz_editor_screen.dart';

/// Admin control room for «نجم الميلاد»: season, Eid switch, hymns / nights /
/// Eid items, weekly quizzes and the end-of-season coupon payout. Only a
/// priest or an admin gets the controls; anyone else sees a notice.
class NogmAdminScreen extends StatefulWidget {
  final UserModel user;
  final NogmRepository? repository;
  final NogmQuizRepository? quizRepository;
  final NogmNotifier? notifier;

  const NogmAdminScreen({
    super.key,
    required this.user,
    this.repository,
    this.quizRepository,
    this.notifier,
  });

  static bool canAdminister(UserModel u) =>
      u.userType == UserType.priest || u.isAdmin;

  @override
  State<NogmAdminScreen> createState() => _NogmAdminScreenState();
}

class _NogmAdminScreenState extends State<NogmAdminScreen> {
  late final NogmNotifier _notifier = widget.notifier ?? NogmNotifier();
  late final NogmRepository _repo = widget.repository ?? NogmRepository();
  late final NogmQuizRepository _quizRepo =
      widget.quizRepository ?? NogmQuizRepository();
  String? _selectedSeasonId;
  bool _paying = false;

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final isAdmin = NogmAdminScreen.canAdminister(widget.user);
    return NogmScaffold(
      title: 'إدارة نجم الميلاد',
      subtitle: 'رصد مباشر • مسار نجم الميلاد',
      body: !isAdmin
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: NogmPlate(
                padding: EdgeInsets.all(24),
                child: Text(
                  'الشاشة دي للإدارة فقط',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textOnDark),
                ),
              ),
            )
          : StreamBuilder<List<NogmSeason>>(
              stream: _repo.watchSeasons(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final seasons = snap.data!;
                if (seasons.isEmpty) return _emptyState();
                final season = seasons.firstWhere(
                  (s) => s.id == _selectedSeasonId,
                  orElse: () => seasons.firstWhere(
                    (s) => s.isActive,
                    orElse: () => seasons.first,
                  ),
                );
                return _body(seasons, season);
              },
            ),
    );
  }

  Widget _emptyState() => Center(
    child: FilledButton.icon(
      key: const Key('nogm-create-season'),
      onPressed: () => _editSeason(null),
      icon: const Icon(Icons.add),
      label: const Text('إنشاء موسم نجم الميلاد'),
    ),
  );

  Widget _body(List<NogmSeason> seasons, NogmSeason season) {
    return StreamBuilder<List<NogmItem>>(
      stream: _repo.watchHymns(season.id),
      builder: (context, hs) => StreamBuilder<List<NogmItem>>(
        stream: _repo.watchNights(season.id, includeEid: true),
        builder: (context, ns) => StreamBuilder<List<NogmQuizModel>>(
          stream: _quizRepo.watchQuizzes(season.id),
          builder: (context, qs) {
            final hymns = hs.data ?? const <NogmItem>[];
            final nights = ns.data ?? const <NogmItem>[];
            final quizzes = qs.data ?? const <NogmQuizModel>[];
            final maxStars =
                hymns.fold<int>(0, (a, e) => a + e.stars) +
                nights.fold<int>(0, (a, e) => a + e.stars) +
                quizzes.fold<int>(0, (a, e) => a + e.maxStars);
            final suggested = (maxStars * 80 + 50) ~/ 100;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                NogmHero(
                  kicker: season.title.isEmpty
                      ? 'برنامج أبناء الملك'
                      : season.title,
                  title: 'إدارة وتوجيه مسار الميلاد الروحي',
                ),
                _seasonCard(seasons, season, maxStars, suggested),
                _eidCard(season),
                _itemsCard('الألحان', hymns, season, NogmItem.hymn),
                _itemsCard(
                  'سهرات كيهك وقداس العيد',
                  nights,
                  season,
                  NogmItem.night,
                ),
                _quizzesCard(season, quizzes),
                _payoutCard(season),
              ],
            );
          },
        ),
      ),
    );
  }

  // ------------------------------------------------------------- widgets

  static const _sectionMeta = <String, (IconData, List<Color>, String?)>{
    'حضور قداس العيد': (Icons.church_rounded, nogmGold, 'بونص حضور استثنائي'),
    'الألحان': (Icons.music_note_rounded, nogmTeal, 'ألحان التقييم'),
    'سهرات كيهك وقداس العيد': (
      Icons.nights_stay_rounded,
      nogmGold,
      'رصد الحضور',
    ),
    'مسابقات الأسبوع': (Icons.quiz_rounded, nogmTeal, 'مسابقات كتابية'),
    'صرف كوبونات الموسم': (
      Icons.redeem_rounded,
      nogmRed,
      'مرحلة ختام المسار وتسليم الهدايا',
    ),
  };

  Widget _card(String title, List<Widget> children, {Widget? trailing}) {
    final m = _sectionMeta[title];
    return NogmSection(
      icon: m?.$1 ?? Icons.calendar_month_rounded,
      gradient: m?.$2 ?? nogmTeal,
      title: title,
      subtitle: m?.$3 ?? (title == 'الموسم' ? 'إعدادات الموسم الأساسية' : null),
      trailing: trailing,
      featured: m?.$2 == nogmGold,
      children: children,
    );
  }

  Text _muted(String t) =>
      Text(t, style: const TextStyle(color: AppColors.textOnDarkMuted));

  Widget _seasonCard(
    List<NogmSeason> seasons,
    NogmSeason s,
    int maxStars,
    int suggested,
  ) {
    return _card(
      'الموسم',
      [
        if (seasons.length > 1)
          DropdownButton<String>(
            value: s.id,
            dropdownColor: AppColors.surface,
            items: [
              for (final x in seasons)
                DropdownMenuItem(
                  value: x.id,
                  child: Text(x.title.isEmpty ? x.id : x.title),
                ),
            ],
            onChanged: (v) => setState(() => _selectedSeasonId = v),
          ),
        Row(
          children: [
            Expanded(
              child: NogmStatTile(
                icon: Icons.star_rounded,
                label: 'النجوم المطلوبة',
                value: '${s.starTarget} نجمة',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: NogmStatTile(
                icon: Icons.military_tech_rounded,
                label: 'أقصى رصيد متاح',
                value: '$maxStars نجمة',
                color: const Color(0xFF7FE6EC),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (maxStars > 0 && suggested != s.starTarget)
          Row(
            children: [
              Expanded(
                child: Text(
                  'المقترح (حوالي 80%): $suggested',
                  key: const Key('nogm-suggested-target'),
                  style: const TextStyle(color: AppColors.accent),
                ),
              ),
              TextButton(
                onPressed: () => _repo.saveSeason(
                  NogmSeason(
                    id: s.id,
                    title: s.title,
                    isActive: s.isActive,
                    startsAt: s.startsAt,
                    endsAt: s.endsAt,
                    starTarget: suggested,
                    eidAttendanceEnabled: s.eidAttendanceEnabled,
                    couponsPaidOut: s.couponsPaidOut,
                  ),
                ),
                child: const Text('استخدمه'),
              ),
            ],
          ),
        SwitchListTile(
          key: const Key('nogm-active-switch'),
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'حالة الموسم الحالية',
            style: TextStyle(color: AppColors.textOnDark, fontSize: 13),
          ),
          subtitle: _muted(
            s.isActive ? 'الموسم نشط ويتلقى المخدومون المهام' : 'الموسم متوقف',
          ),
          value: s.isActive,
          onChanged: (v) => _repo.saveSeason(
            NogmSeason(
              id: s.id,
              title: s.title,
              isActive: v,
              startsAt: s.startsAt,
              endsAt: s.endsAt,
              starTarget: s.starTarget,
              eidAttendanceEnabled: s.eidAttendanceEnabled,
              couponsPaidOut: s.couponsPaidOut,
            ),
          ),
        ),
      ],
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NogmMiniButton(
            icon: Icons.edit_rounded,
            tooltip: 'تعديل الموسم',
            onPressed: () => _editSeason(s),
          ),
          NogmMiniButton(
            icon: Icons.add_rounded,
            tooltip: 'موسم جديد',
            onPressed: () => _editSeason(null),
          ),
        ],
      ),
    );
  }

  Widget _eidCard(NogmSeason s) => _card('حضور قداس العيد', [
    SwitchListTile(
      key: const Key('nogm-eid-switch'),
      contentPadding: EdgeInsets.zero,
      title: const Text(
        'تفعيل حضور قداس العيد',
        style: TextStyle(color: AppColors.textOnDark),
      ),
      subtitle: null,
      value: s.eidAttendanceEnabled,
      onChanged: (v) async {
        await _repo.setEidAttendance(s.id, v);
        if (v) {
          final m = NogmNotifier.eidEnabledMessage(s);
          unawaited(_notifier.notifyChildren(title: m.title, body: m.body));
        }
      },
    ),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 16,
          color: AppColors.textOnDarkMuted,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _muted(
            'عند التفعيل، ستظهر بطاقة قداس العيد في شاشات الأطفال والخدام لاحتساب بونص الحضور.',
          ),
        ),
      ],
    ),
  ]);

  Widget _itemsCard(
    String title,
    List<NogmItem> items,
    NogmSeason s,
    String defaultKind,
  ) {
    final isHymn = defaultKind == NogmItem.hymn;
    return _card(
      title,
      [
        if (items.isEmpty) _muted('لسه مفيش عناصر'),
        for (final it in items)
          NogmRow(
            icon: isHymn
                ? Icons.graphic_eq_rounded
                : (it.kind == NogmItem.eid
                      ? Icons.church_rounded
                      : Icons.nights_stay_rounded),
            iconColor: it.kind == NogmItem.hymn
                ? const Color(0xFF7FE6EC)
                : const Color(0xFFD3A34E),
            title: it.kind == NogmItem.eid ? '${it.title} (العيد)' : it.title,
            subtitle: '${it.stars} نجمة · ${it.coupons} كوبون',
            onTap: () => _editItem(s, it),
            actions: [
              if (it.kind == NogmItem.night || it.kind == NogmItem.eid)
                KeyedSubtree(
                  key: Key('nogm-remind-${it.id}'),
                  child: NogmMiniButton(
                    icon: Icons.notifications_active_outlined,
                    tooltip: 'ابعت تذكير للأطفال',
                    color: AppColors.accent,
                    onPressed: () => _remind(it),
                  ),
                ),
              NogmMiniButton(
                icon: Icons.edit_rounded,
                onPressed: () => _editItem(s, it),
              ),
              NogmMiniButton(
                icon: Icons.delete_outline_rounded,
                color: AppColors.danger,
                onPressed: () => _confirmDeleteItem(it),
              ),
            ],
          ),
      ],
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NogmAddPill(
            label: isHymn ? 'إضافة لحن' : 'سهرة',
            onTap: () => _editItem(s, null, kind: defaultKind),
          ),
          if (!isHymn) ...[
            const SizedBox(width: 6),
            NogmAddPill(
              label: 'قداس',
              gold: true,
              onTap: () => _editItem(s, null, kind: NogmItem.eid),
            ),
          ],
        ],
      ),
    );
  }

  Widget _quizzesCard(NogmSeason s, List<NogmQuizModel> quizzes) => _card(
    'مسابقات الأسبوع',
    [
      if (quizzes.isEmpty) _muted('لسه مفيش مسابقات'),
      for (final q in quizzes)
        NogmRow(
          icon: Icons.quiz_rounded,
          title: 'مسابقة ${q.week}: ${q.title}',
          subtitle:
              '${q.questions.length} أسئلة • ${q.durationSec} ثانية • لحد ${q.maxStars} نجمة'
              '${q.firstSolverName.isEmpty ? '' : ' • الأول: ${q.firstSolverName}'}',
          onTap: () => _openQuizEditor(s, q),
          actions: [
            NogmMiniButton(
              icon: Icons.edit_rounded,
              onPressed: () => _openQuizEditor(s, q),
            ),
            NogmMiniButton(
              icon: Icons.delete_outline_rounded,
              color: AppColors.danger,
              onPressed: () => _confirmDeleteQuiz(q),
            ),
          ],
        ),
    ],
    trailing: NogmAddPill(
      label: 'إضافة مسابقة',
      gold: true,
      onTap: () => _openQuizEditor(s, null),
    ),
  );

  Widget _payoutCard(NogmSeason s) => _card('صرف كوبونات الموسم', [
    _muted(
      s.couponsPaidOut
          ? 'الكوبونات اتصرفت لكل الأطفال ✅'
          : 'كل طفل هياخد الكوبونات اللي جمعها — وصل للنجمة ولا لأ.',
    ),
    const SizedBox(height: 8),
    const NogmWarningBox(
      'هذا الإجراء سيقوم بتحويل كافة النجوم المحققة إلى كوبونات في حسابات الأطفال بالمتجر بشكل نهائي ولا يمكن التراجع عنه.',
    ),
    const SizedBox(height: 12),
    NogmGradientButton(
      key: const Key('nogm-payout-button'),
      gradient: nogmRed,
      icon: Icons.redeem_rounded,
      onPressed: (_paying || s.couponsPaidOut) ? null : () => _payout(s),
      label: _paying ? 'جاري الصرف…' : 'صرف كوبونات الموسم وتوزيع الهدايا',
    ),
  ]);

  // ------------------------------------------------------------- actions

  Future<void> _remind(NogmItem it) async {
    final m = NogmNotifier.nightReminderMessage(title: it.title);
    final n = await _notifier.notifyChildren(title: m.title, body: m.body);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('اتبعت التذكير لـ $n طفل')));
  }

  Future<void> _payout(NogmSeason s) async {
    final ok = await showNogmDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('صرف كوبونات الموسم؟'),
        content: const Text(
          'هتتضاف لكل طفل الكوبونات اللي جمعها في الموسم. لو الصرف اتكرر مش هيتضاف حاجة تاني.',
        ),
        actions: [
          TextButton(
            key: const Key('nogm-payout-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('nogm-payout-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('صرف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _paying = true);
    final progress = ValueNotifier<String>('جاري التجهيز…');
    showNogmDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder<String>(
            valueListenable: progress,
            builder: (_, v, __) => Row(
              children: [
                const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(v)),
              ],
            ),
          ),
        ),
      ),
    );
    NogmPayoutResult? result;
    Object? error;
    try {
      result = await _repo.payoutSeasonCoupons(
        seasonId: s.id,
        paidBy: widget.user.id,
        onProgress: (d, t) => progress.value = 'اتصرف لـ $d من $t',
      );
      if (result.failed == 0)
        await _repo.markSeasonPaidOut(s.id, widget.user.id);
    } catch (e) {
      error = e;
    }
    if (mounted) Navigator.of(context, rootNavigator: true).pop();
    progress.dispose();
    if (!mounted) return;
    setState(() => _paying = false);
    if (error != null) {
      _snack('تعذر الصرف، جرّب تاني — اللي اتصرف مش هيتكرر');
    } else if (result!.failed > 0) {
      _snack(
        'اتصرف لـ ${result.paid} وفشل ${result.failed} — ادوس صرف تاني لاستكمال الباقي',
      );
    } else {
      _snack('تم صرف الكوبونات لـ ${result.paid} طفل');
    }
  }

  Future<void> _confirmDeleteItem(NogmItem it) async {
    final ok = await _confirm(
      'مسح "${it.title}"؟',
      'النجوم اللي الأطفال خدوها قبل كده هتفضل زي ما هي.',
    );
    if (ok) await _repo.deleteItem(it);
  }

  Future<void> _confirmDeleteQuiz(NogmQuizModel q) async {
    final ok = await _confirm(
      'مسح مسابقة "${q.title}"؟',
      'هتتمسح معاها مفاتيح الإجابة ومحاولات الأطفال.',
    );
    if (ok) await _quizRepo.deleteQuiz(q.id);
  }

  Future<bool> _confirm(String title, String body) async =>
      await showNogmDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('مسح'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _openQuizEditor(NogmSeason s, NogmQuizModel? q) =>
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NogmQuizEditorScreen(
            host: widget.user,
            season: s,
            quiz: q,
            repository: _quizRepo,
          ),
        ),
      );

  Future<void> _editSeason(NogmSeason? s) async {
    final year = TextEditingController(text: s?.id ?? '${DateTime.now().year}');
    final title = TextEditingController(text: s?.title ?? 'نجم الميلاد');
    final target = TextEditingController(text: '${s?.starTarget ?? 100}');
    DateTime? starts = s?.startsAt;
    DateTime? ends = s?.endsAt;
    var active = s?.isActive ?? true;
    final saved = await showNogmDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(s == null ? 'موسم جديد' : 'تعديل الموسم'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: year,
                  enabled: s == null,
                  decoration: const InputDecoration(
                    labelText: 'السنة (كود الموسم)',
                  ),
                ),
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'الاسم'),
                ),
                TextField(
                  controller: target,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'النجوم المطلوبة للنجمة',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: starts ?? DateTime.now(),
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setD(() => starts = d);
                  },
                  child: Text(
                    starts == null
                        ? 'تاريخ البداية'
                        : 'يبدأ: ${starts!.day}/${starts!.month}/${starts!.year}',
                  ),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: ends ?? DateTime.now(),
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) {
                      setD(
                        () => ends = DateTime(d.year, d.month, d.day, 23, 59),
                      );
                    }
                  },
                  child: Text(
                    ends == null
                        ? 'تاريخ النهاية'
                        : 'ينتهي: ${ends!.day}/${ends!.month}/${ends!.year}',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('مفعّل'),
                  value: active,
                  onChanged: (v) => setD(() => active = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && year.text.trim().isNotEmpty) {
      final id = year.text.trim();
      await _repo.saveSeason(
        NogmSeason(
          id: id,
          title: title.text.trim(),
          isActive: active,
          startsAt: starts,
          endsAt: ends,
          starTarget: int.tryParse(target.text.trim()) ?? 100,
          eidAttendanceEnabled: s?.eidAttendanceEnabled ?? false,
          couponsPaidOut: s?.couponsPaidOut ?? false,
        ),
      );
      if (mounted) setState(() => _selectedSeasonId = id);
    }
    // Controllers left to GC: disposing them now races the dialog's
    // closing animation.
  }

  Future<void> _editItem(NogmSeason s, NogmItem? it, {String? kind}) async {
    final k = it?.kind ?? kind ?? NogmItem.hymn;
    final title = TextEditingController(text: it?.title ?? '');
    final stars = TextEditingController(text: '${it?.stars ?? 5}');
    final coupons = TextEditingController(text: '${it?.coupons ?? 2}');
    final order = TextEditingController(text: '${it?.order ?? 0}');
    final ok = await showNogmDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(it == null ? 'عنصر جديد' : 'تعديل'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: InputDecoration(
                  labelText: k == NogmItem.hymn
                      ? 'اسم اللحن'
                      : k == NogmItem.eid
                      ? 'اسم قداس العيد'
                      : 'اسم السهرة',
                ),
              ),
              TextField(
                controller: stars,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'النجوم'),
              ),
              TextField(
                controller: coupons,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'الكوبونات'),
              ),
              TextField(
                controller: order,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'الترتيب'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok == true && title.text.trim().isNotEmpty) {
      await _repo.saveItem(
        NogmItem(
          id: it?.id ?? '',
          seasonId: s.id,
          title: title.text.trim(),
          stars: int.tryParse(stars.text.trim()) ?? 0,
          coupons: int.tryParse(coupons.text.trim()) ?? 0,
          order: int.tryParse(order.text.trim()) ?? 0,
          kind: k,
          date: it?.date,
          hymnId: it?.hymnId,
        ),
      );
      if (it == null && k == NogmItem.hymn) {
        final m = NogmNotifier.newHymnMessage(title: title.text.trim());
        unawaited(_notifier.notifyChildren(title: m.title, body: m.body));
      }
    }
    // The controllers are not disposed here: the dialog is still animating
    // closed and its TextFields would use them after disposal.
  }
}
