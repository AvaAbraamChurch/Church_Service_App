import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_quiz_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;
import 'package:mobile_scanner/mobile_scanner.dart';

import '../bible_widgets.dart';
import 'bible_quiz_editor_screen.dart';
import 'bible_quiz_manage_screen.dart';
import 'bible_quiz_take_screen.dart';

/// Card on the Bible home screen.
/// * Children: "scan the quiz QR" — opens the camera.
/// * Staff: opens the list of quizzes (create, print QR, results). Staff can
///   also scan, to try a quiz the way children see it.
class BibleQuizBanner extends StatelessWidget {
  final UserModel user;
  const BibleQuizBanner({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final staff = BibleQuizRepository.isStaff(user);
    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.card,
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: () => staff
            ? Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BibleQuizzesScreen(user: user),
                ),
              )
            : scanAndOpenBibleQuiz(context, user),
        child: Padding(
          padding: AppSpacing.card,
          child: Row(
            children: [
              Icon(
                staff ? Icons.quiz_rounded : Icons.qr_code_scanner_rounded,
                color: AppColors.accent,
                size: 28,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مسابقة درس الكتاب',
                      style: TextStyle(
                        fontFamily: BibleStyle.uiFont,
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                    Text(
                      staff
                          ? 'أنشئ مسابقة واطبع الـ QR الخاص بها'
                          : 'امسح كود المسابقة وجاوب واكسب نقاط',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: BibleStyle.uiFont,
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the camera, and if a Bible-quiz QR is scanned, opens that quiz.
Future<void> scanAndOpenBibleQuiz(BuildContext context, UserModel user) async {
  final raw = await Navigator.push<String>(
    context,
    MaterialPageRoute(builder: (_) => const _BibleQuizScannerScreen()),
  );
  if (raw == null || !context.mounted) return;
  final payload = BibleQuizQrPayload.tryParse(raw);
  if (payload == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'هذا الكود ليس كود مسابقة',
          style: TextStyle(fontFamily: BibleStyle.uiFont),
        ),
      ),
    );
    return;
  }
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => BibleQuizTakeScreen(user: user, payload: payload),
    ),
  );
}

class _BibleQuizScannerScreen extends StatefulWidget {
  const _BibleQuizScannerScreen();

  @override
  State<_BibleQuizScannerScreen> createState() =>
      _BibleQuizScannerScreenState();
}

class _BibleQuizScannerScreenState extends State<_BibleQuizScannerScreen> {
  final _controller = MobileScannerController();
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (code == null || code.isEmpty) return;
    _done = true;
    Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: BibleStyle.appBar('امسح كود المسابقة'),
        body: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(controller: _controller, onDetect: _onDetect),
            Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.accent, width: 3),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
            const Positioned(
              left: AppSpacing.xl,
              right: AppSpacing.xl,
              bottom: 48,
              child: Text(
                'وجّه الكاميرا على الكود المطبوع للمسابقة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 15,
                  color: Colors.white,
                  shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Staff list of quizzes.
class BibleQuizzesScreen extends StatelessWidget {
  final UserModel user;
  BibleQuizzesScreen({super.key, required this.user});

  final _repo = BibleQuizRepository();

  Future<void> _create(BuildContext context) async {
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => BibleQuizEditorScreen(host: user)),
    );
    if (id != null && context.mounted) _open(context, id);
  }

  void _open(BuildContext context, String id) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => BibleQuizManageScreen(user: user, quizId: id),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: BibleStyle.appBar(
            'مسابقات درس الكتاب',
            actions: [
              IconButton(
                tooltip: 'جرّب كمخدوم (امسح الكود)',
                icon: const Icon(Icons.qr_code_scanner_rounded),
                onPressed: () => scanAndOpenBibleQuiz(context, user),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: AppColors.accent,
            foregroundColor: teal900,
            onPressed: () => _create(context),
            icon: const Icon(Icons.add),
            label: const Text(
              'مسابقة جديدة',
              style: TextStyle(fontFamily: BibleStyle.uiFont),
            ),
            shape: RoundedRectangleBorder(borderRadius: AppRadius.card),
          ),
          body: StreamBuilder<List<BibleQuizModel>>(
            stream: _repo.watchQuizzes(),
            builder: (context, snap) {
              if (snap.hasError) {
                return const BibleMessage(
                  icon: Icons.error_outline,
                  text: 'تعذر تحميل المسابقات',
                );
              }
              if (!snap.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                );
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return const BibleMessage(
                  icon: Icons.quiz_outlined,
                  text: 'لا توجد مسابقات بعد',
                  subtext:
                      'اضغط «مسابقة جديدة»، اكتب الأسئلة، واطبع الـ QR للمخدومين.',
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  96,
                ),
                children: [for (final q in list) _tile(context, q)],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, BibleQuizModel q) {
    final when = q.createdAt == null
        ? ''
        : intl.DateFormat('d/M/y', 'ar').format(q.createdAt!);
    final classes = q.targetClasses.isEmpty
        ? 'كل الفصول'
        : q.targetClasses.join('، ');
    return Container(
      margin: AppSpacing.listGap,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: AppRadius.card,
        boxShadow: AppElevation.soft,
      ),
      child: ListTile(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        leading: CircleAvatar(
          backgroundColor: q.isOpen ? AppColors.success : teal50,
          child: Icon(
            q.isOpen ? Icons.lock_open_rounded : Icons.lock_rounded,
            color: q.isOpen ? Colors.white : teal700,
          ),
        ),
        title: Text(
          q.title,
          style: const TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 15,
            color: teal900,
          ),
        ),
        subtitle: Text(
          '${toArabicDigits(q.questions.length)} سؤال • '
          '${toArabicDigits(q.pointsPerCorrect)} نقاط لكل إجابة صحيحة\n'
          '$classes${when.isEmpty ? '' : ' • $when'}',
          style: const TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 11,
            height: 1.5,
            color: AppColors.textOnLightMuted,
          ),
        ),
        isThreeLine: true,
        trailing: Text(
          q.isOpen ? 'مفتوحة' : 'مقفولة',
          style: TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 12,
            color: q.isOpen ? AppColors.success : AppColors.textOnLightMuted,
          ),
        ),
        onTap: () => _open(context, q.id),
      ),
    );
  }
}
