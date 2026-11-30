import 'dart:async';
import 'package:church/core/styles/button_themes.dart';

import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_quiz_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import '../bible_widgets.dart';
import 'bible_quiz_editor_screen.dart';
import 'bible_quiz_qr.dart';

/// Staff screen for one quiz: open/close it, print its QR, and see results.
///
/// While this screen is open, new submissions are graded automatically on
/// this device and the children's points are credited (once each).
class BibleQuizManageScreen extends StatefulWidget {
  final UserModel user;
  final String quizId;
  const BibleQuizManageScreen({
    super.key,
    required this.user,
    required this.quizId,
  });

  @override
  State<BibleQuizManageScreen> createState() => _BibleQuizManageScreenState();
}

class _BibleQuizManageScreenState extends State<BibleQuizManageScreen> {
  final _repo = BibleQuizRepository();
  StreamSubscription<BibleQuizModel?>? _quizSub;
  StreamSubscription<List<BibleQuizSubmission>>? _subsSub;

  BibleQuizModel? _quiz;
  bool _loaded = false;
  BibleQuizKey? _key;
  String? _keyError;
  List<BibleQuizSubmission> _subs = const [];
  final Set<String> _grading = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _quizSub = _repo.watchQuiz(widget.quizId).listen((q) {
      if (mounted) {
        setState(() {
          _quiz = q;
          _loaded = true;
        });
      }
    });
    _subsSub = _repo.watchSubmissions(widget.quizId).listen(_onSubmissions);
    _loadKey();
  }

  @override
  void dispose() {
    _quizSub?.cancel();
    _subsSub?.cancel();
    super.dispose();
  }

  Future<void> _loadKey() async {
    try {
      final k = await _repo.getKey(widget.quizId);
      if (mounted) {
        setState(() {
          _key = k;
          _keyError = k == null ? 'لا يوجد كود لهذه المسابقة' : null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _keyError = 'تعذر تحميل الكود');
    }
  }

  void _onSubmissions(List<BibleQuizSubmission> list) {
    if (!mounted) return;
    setState(() => _subs = list);
    for (final s in list) {
      if (s.graded || _grading.contains(s.uid)) continue;
      _grading.add(s.uid);
      _repo
          .grade(quizId: widget.quizId, uid: s.uid, gradedBy: widget.user.id)
          .catchError((Object e) {
            debugPrint('Bible quiz: grading failed for ${s.uid}: $e');
            return false;
          })
          .whenComplete(() {
            // Allow a retry on the next snapshot if it didn't stick.
            if (mounted) _grading.remove(s.uid);
          });
    }
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(t, style: const TextStyle(fontFamily: BibleStyle.uiFont)),
    ),
  );

  Future<void> _run(Future<void> Function() job, {String? done}) async {
    setState(() => _busy = true);
    try {
      await job();
      if (done != null && mounted) _snack(done);
    } catch (e) {
      debugPrint('Bible quiz action failed: $e');
      if (mounted) _snack('حصلت مشكلة، حاول تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(
    String title,
    String body,
    String action, {
    bool danger = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            title,
            style: const TextStyle(fontFamily: BibleStyle.uiFont),
          ),
          content: Text(
            body,
            style: const TextStyle(fontFamily: BibleStyle.uiFont),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: danger
                  ? FilledButton.styleFrom(
                      backgroundColor: readableFilled(AppColors.danger),
                      foregroundColor:
                          onColorFor(readableFilled(AppColors.danger)),
                    )
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _edit(BibleQuizModel q) async {
    final key = _key ?? await _repo.getKey(q.id);
    if (!mounted) return;
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BibleQuizEditorScreen(host: widget.user, quiz: q, quizKey: key),
      ),
    );
    if (id != null) _loadKey();
  }

  Future<void> _regenerate() async {
    final ok = await _confirm(
      'عمل كود جديد؟',
      'الـ QR المطبوع حالياً هيبطل يشتغل، ولازم تطبع الكود الجديد. '
          'استخدمها لو الكود القديم اتسرّب.',
      'كود جديد',
    );
    if (!ok) return;
    await _run(() async {
      await _repo.regenerateCode(widget.quizId);
      await _loadKey();
    }, done: 'تم عمل كود جديد — اطبعه من جديد');
  }

  Future<void> _delete() async {
    final ok = await _confirm(
      'حذف المسابقة؟',
      'هيتمسح السؤال والإجابات والنتايج. النقاط اللي اتضافت للمخدومين هتفضل.',
      'حذف',
      danger: true,
    );
    if (!ok) return;
    await _run(() => _repo.deleteQuiz(widget.quizId));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final q = _quiz;
    return ThemedScaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          length: 2,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: BibleStyle.appBar(
              q?.title ?? 'المسابقة',
              actions: [
                if (q != null)
                  PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'edit') _edit(q);
                      if (v == 'regen') _regenerate();
                      if (v == 'delete') _delete();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('تعديل الأسئلة'),
                      ),
                      PopupMenuItem(
                        value: 'regen',
                        child: Text('عمل كود جديد'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('حذف المسابقة'),
                      ),
                    ],
                  ),
              ],
              bottom: TabBar(
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                indicatorColor: AppColors.accent,
                labelStyle: const TextStyle(fontFamily: BibleStyle.uiFont),
                tabs: [
                  const Tab(text: 'الكود'),
                  Tab(text: 'النتايج (${toArabicDigits(_subs.length)})'),
                ],
              ),
            ),
            body: !_loaded
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : q == null
                ? const BibleMessage(
                    icon: Icons.help_outline,
                    text: 'المسابقة غير موجودة',
                  )
                : TabBarView(children: [_codeTab(q), _resultsTab(q)]),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ code tab

  Widget _codeTab(BibleQuizModel q) {
    final key = _key;
    final payload = key == null ? null : BibleQuizQrPayload(q.id, key.code);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Material(
          color: q.isOpen ? AppColors.success : AppColors.surface,
          borderRadius: AppRadius.card,
          child: SwitchListTile(
            value: q.isOpen,
            onChanged: _busy
                ? null
                : (v) => _run(
                    () => _repo.setOpen(q.id, v),
                    done: v ? 'المسابقة مفتوحة للمخدومين' : 'المسابقة اتقفلت',
                  ),
            title: Text(
              q.isOpen ? 'المسابقة مفتوحة' : 'المسابقة مقفولة',
              style: const TextStyle(
                fontFamily: BibleStyle.uiFont,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              q.isOpen
                  ? 'المخدومين يقدروا يمسحوا الكود ويجاوبوا دلوقتي. اقفلها بعد الدرس.'
                  : 'افتحها وقت الدرس عشان المخدومين يقدروا يجاوبوا.',
              style: const TextStyle(
                fontFamily: BibleStyle.uiFont,
                fontSize: 12,
                color: Colors.white70,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        if (payload != null)
          Center(child: BibleQuizQrView(payload: payload, size: 240))
        else
          BibleMessage(
            icon: Icons.qr_code_2,
            text: _keyError ?? 'جارِ تحميل الكود…',
            loading: _keyError == null,
          ),
        const SizedBox(height: AppSpacing.md),
        Text(
          '${toArabicDigits(q.questions.length)} سؤال • '
          '${toArabicDigits(q.pointsPerCorrect)} نقاط لكل إجابة صح • '
          '${q.targetClasses.isEmpty ? 'كل الفصول' : q.targetClasses.join('، ')}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 12,
            color: AppColors.textOnDarkMuted,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: teal900,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
                onPressed: payload == null || _busy
                    ? null
                    : () => _run(
                        () => BibleQuizQrExport.printCard(
                          title: q.title,
                          payload: payload,
                        ),
                      ),
                icon: const Icon(Icons.print_rounded),
                label: const Text(
                  'طباعة',
                  style: TextStyle(fontFamily: BibleStyle.uiFont),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
                onPressed: payload == null || _busy
                    ? null
                    : () => _run(
                        () => BibleQuizQrExport.savePng(
                          title: q.title,
                          payload: payload,
                        ),
                        done: 'تم حفظ صورة الكود',
                      ),
                icon: const Icon(Icons.download_rounded),
                label: const Text(
                  'حفظ صورة',
                  style: TextStyle(fontFamily: BibleStyle.uiFont),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        const Text(
          'الكود ثابت: تقدر تطبعه مرة وتستخدمه كل ما تفتح المسابقة. '
          'لو اتصوّر واتبعت لحد برّه الدرس، اقفل المسابقة أو اعمل كود جديد من القائمة.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 12,
            height: 1.6,
            color: AppColors.textOnDarkMuted,
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------- results tab

  Widget _resultsTab(BibleQuizModel q) {
    final graded = _subs.where((s) => s.graded).toList();
    final pending = _subs.length - graded.length;
    final total = q.questions.length;
    final avg = graded.isEmpty
        ? 0
        : (graded.fold<int>(0, (a, s) => a + s.correctCount) / graded.length)
              .round();
    final points = graded.fold<int>(0, (a, s) => a + s.awardedPoints);
    final ranked = [..._subs]
      ..sort((a, b) {
        final c = b.correctCount.compareTo(a.correctCount);
        if (c != 0) return c;
        return (a.submittedAt ?? DateTime.now()).compareTo(
          b.submittedAt ?? DateTime.now(),
        );
      });

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      decoration: const BoxDecoration(
        color: BibleStyle.page,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              _stat(
                'جاوبوا',
                toArabicDigits(_subs.length),
                Icons.groups_rounded,
              ),
              _stat(
                'متوسط الصح',
                '${toArabicDigits(avg)}/${toArabicDigits(total)}',
                Icons.insights,
              ),
              _stat('نقاط ممنوحة', toArabicDigits(points), Icons.stars_rounded),
            ],
          ),
          if (pending > 0) ...[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      await _repo.gradeAllPending(q.id, widget.user.id);
                    }, done: 'تم التصحيح'),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(
                'صحّح الباقي (${toArabicDigits(pending)})',
                style: const TextStyle(fontFamily: BibleStyle.uiFont),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          if (_subs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Text(
                'لسه محدش جاوب',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  color: AppColors.textOnLightMuted,
                ),
              ),
            ),
          for (var i = 0; i < ranked.length; i++) _tile(ranked[i], i, total),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, IconData icon) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: AppRadius.button,
        boxShadow: AppElevation.soft,
      ),
      child: Column(
        children: [
          Icon(icon, color: teal600, size: 20),
          Text(
            value,
            style: const TextStyle(
              fontFamily: BibleStyle.uiFont,
              fontSize: 18,
              color: teal900,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontFamily: BibleStyle.uiFont,
              fontSize: 11,
              color: AppColors.textOnLightMuted,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _tile(BibleQuizSubmission s, int rank, int total) {
    final when = s.submittedAt == null
        ? ''
        : intl.DateFormat('h:mm a', 'ar').format(s.submittedAt!.toLocal());
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: s.graded && rank < 3 ? AppColors.accent : teal50,
        child: Text(
          toArabicDigits(rank + 1),
          style: const TextStyle(fontFamily: BibleStyle.uiFont, color: teal900),
        ),
      ),
      title: Text(
        s.name,
        style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 14),
      ),
      subtitle: Text(
        [
          if (s.userClass.isNotEmpty) s.userClass,
          if (when.isNotEmpty) when,
        ].join(' • '),
        style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 11),
      ),
      trailing: s.graded
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${toArabicDigits(s.correctCount)}/${toArabicDigits(total)}',
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 15,
                    color: teal900,
                  ),
                ),
                if (s.awardedPoints > 0)
                  Text(
                    '+${toArabicDigits(s.awardedPoints)} نقطة',
                    style: const TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 11,
                      color: AppColors.success,
                    ),
                  ),
              ],
            )
          : const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: teal500),
            ),
    );
  }
}
