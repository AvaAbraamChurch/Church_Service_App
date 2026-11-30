import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_quiz_repository.dart';
import 'package:church/modules/Home/Nogm/nogm_quiz_take_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRepo extends NogmQuizRepository {
  _FakeRepo({
    this.remainingMs = 90000,
    this.result,
    this.startError,
    this.submitError,
  }) : super(
         firestore: FakeFirebaseFirestore(),
         tokenProvider: () async => 't',
       );

  final int remainingMs;
  final NogmQuizResult? result;
  final NogmQuizException? startError;
  final NogmQuizException? submitError;
  int starts = 0;
  final List<List<String>> submitted = [];

  @override
  Stream<NogmQuizAttempt?> watchMyAttempt(String quizId, String uid) =>
      Stream.value(null);

  @override
  Future<NogmQuizStart> start(String quizId) async {
    starts++;
    if (startError != null) throw startError!;
    // The device clock is irrelevant: only deadline - serverNow counts.
    return NogmQuizStart(
      startedAt: 1000000,
      deadlineMs: 1000000 + remainingMs,
      serverNowMs: 1000000,
    );
  }

  @override
  Future<NogmQuizResult> submit(String quizId, List<String> answers) async {
    submitted.add(answers);
    if (submitError != null) throw submitError!;
    return result ??
        const NogmQuizResult(
          correctCount: 1,
          total: 2,
          starsAwarded: 10,
          couponsAwarded: 5,
          firstSolver: false,
          starReached: false,
          correctAnswers: ['0', '1'],
        );
  }
}

const _q = BibleQuizQuestion(text: 'سؤال؟', options: ['أ', 'ب']);
final _quiz = NogmQuizModel(
  id: 'q1',
  seasonId: '2026',
  week: 1,
  title: 'مسابقة',
  questions: const [_q, _q],
  durationSec: 90,
  baseStars: 20,
  baseCoupons: 10,
  firstBonusPercent: 20,
);
final _user = UserModel.fromMap({
  'fullName': 'C',
  'userType': 'CH',
  'userClass': 'X',
  'gender': 'M',
}, id: 'c1');

Future<void> _pump(WidgetTester t, _FakeRepo repo) async {
  t.view.physicalSize = const Size(900, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(const SizedBox()); // drop any previous screen's state
  await t.pumpWidget(
    MaterialApp(
      home: NogmQuizTakeScreen(user: _user, quiz: _quiz, repository: repo),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('nothing starts until the child taps ابدأ', (t) async {
    final repo = _FakeRepo();
    await _pump(t, repo);
    expect(repo.starts, 0);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    expect(repo.starts, 1);
    expect(find.byKey(const Key('nogm-timer')), findsOneWidget);
  });

  testWidgets('the countdown comes from the server deadline and ticks', (
    t,
  ) async {
    final repo = _FakeRepo(remainingMs: 65000);
    await _pump(t, repo);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    expect(
      (t.widget(find.byKey(const Key('nogm-timer'))) as Text).data,
      '01:05',
    );
    await t.pump(const Duration(seconds: 5));
    expect(
      (t.widget(find.byKey(const Key('nogm-timer'))) as Text).data,
      '01:00',
    );
  });

  testWidgets('auto-submits once when the time reaches zero', (t) async {
    final repo = _FakeRepo(remainingMs: 3000);
    await _pump(t, repo);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-option-0-1'))); // Q1: answer "1"
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 3)); // extra ticks must not resubmit
    await t.pumpAndSettle();
    expect(repo.submitted.length, 1);
    expect(repo.submitted.first, ['1', '']); // Q2 unanswered → ''
    expect(find.byKey(const Key('nogm-result')), findsOneWidget);
  });

  testWidgets('manual submit sends the chosen answers', (t) async {
    final repo = _FakeRepo();
    await _pump(t, repo);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-option-0-0')));
    await t.tap(find.byKey(const Key('nogm-option-1-1')));
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-submit')));
    await t.pumpAndSettle();
    expect(repo.submitted, [
      ['0', '1'],
    ]);
  });

  testWidgets('first-solver banner only when the server says so', (t) async {
    final first = _FakeRepo(
      result: const NogmQuizResult(
        correctCount: 2,
        total: 2,
        starsAwarded: 24,
        couponsAwarded: 12,
        firstSolver: true,
        starReached: false,
        correctAnswers: ['0', '1'],
      ),
    );
    await _pump(t, first);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-submit')));
    await t.pumpAndSettle();
    expect(find.textContaining('أنت الأول'), findsOneWidget);
    expect(find.textContaining('24'), findsWidgets);

    final normal = _FakeRepo();
    await _pump(t, normal);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-submit')));
    await t.pumpAndSettle();
    expect(find.textContaining('أنت الأول'), findsNothing);
  });

  testWidgets('a refused start shows the Arabic reason', (t) async {
    final repo = _FakeRepo(
      startError: const NogmQuizException('already_submitted'),
    );
    await _pump(t, repo);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pumpAndSettle();
    expect(
      find.text(const NogmQuizException('already_submitted').messageAr),
      findsOneWidget,
    );
    expect(find.byKey(const Key('nogm-timer')), findsNothing);
  });

  testWidgets('a time_up on submit shows the Arabic reason, no result', (
    t,
  ) async {
    final repo = _FakeRepo(submitError: const NogmQuizException('time_up'));
    await _pump(t, repo);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-submit')));
    await t.pumpAndSettle();
    expect(
      find.text(const NogmQuizException('time_up').messageAr),
      findsOneWidget,
    );
    expect(find.byKey(const Key('nogm-result')), findsNothing);
  });

  testWidgets('the review shows my answer next to the right one', (t) async {
    final repo = _FakeRepo();
    await _pump(t, repo);
    await t.tap(find.byKey(const Key('nogm-start')));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-option-0-1'))); // wrong, key is 0
    await t.tap(find.byKey(const Key('nogm-option-1-1'))); // right
    await t.pump();
    await t.tap(find.byKey(const Key('nogm-submit')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('nogm-review-0-wrong')), findsOneWidget);
    expect(find.byKey(const Key('nogm-review-1-right')), findsOneWidget);
    expect(find.text('إجابتك: ب'), findsNWidgets(2));
    expect(find.text('الإجابة الصح: أ'), findsOneWidget);
    expect(find.text('50٪'), findsOneWidget);
  });
}
