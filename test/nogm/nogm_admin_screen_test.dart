import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_quiz_repository.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/core/services/nogm_notifier.dart';
import 'package:church/modules/Home/Nogm/nogm_admin_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _user(String type, {bool admin = false}) => UserModel.fromMap({
  'fullName': 'U',
  'userType': type,
  'userClass': 'X',
  'gender': 'M',
  'isAdmin': admin,
}, id: 'u1');

class _SpyRepo extends NogmRepository {
  _SpyRepo(FakeFirebaseFirestore fs, this.result) : super(firestore: fs);
  final NogmPayoutResult result;
  int payoutCalls = 0;
  int markCalls = 0;

  @override
  Future<NogmPayoutResult> payoutSeasonCoupons({
    required String seasonId,
    required String paidBy,
    void Function(int done, int total)? onProgress,
  }) async {
    payoutCalls++;
    onProgress?.call(1, 1);
    return result;
  }

  @override
  Future<void> markSeasonPaidOut(String seasonId, String paidBy) async {
    markCalls++;
    return super.markSeasonPaidOut(seasonId, paidBy);
  }
}

void main() {
  late FakeFirebaseFirestore fs;

  late List<String> sentTitles;
  NogmNotifier spyNotifier() => NogmNotifier(
    firestore: fs,
    sender:
        ({
          required userId,
          required title,
          required body,
          required data,
          required type,
          fcmTokens,
        }) async => sentTitles.add(title),
  );

  Future<void> pump(WidgetTester t, UserModel u, NogmRepository repo) async {
    t.view.physicalSize = const Size(900, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: NogmAdminScreen(
          user: u,
          repository: repo,
          quizRepository: NogmQuizRepository(firestore: fs),
          notifier: spyNotifier(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  setUp(() async {
    fs = FakeFirebaseFirestore();
    sentTitles = [];
    await fs.collection('users').doc('c1').set({
      'userType': 'CH',
      'userClass': 'X',
    });
    await fs.collection('nogmSeasons').doc('2026').set({
      'title': 'نجم الميلاد 2026',
      'isActive': true,
      'starTarget': 50,
      'eidAttendanceEnabled': false,
      'couponsPaidOut': false,
    });
  });

  testWidgets('a non-admin servant sees no payout button', (t) async {
    await pump(t, _user('SV'), NogmRepository(firestore: fs));
    expect(find.byKey(const Key('nogm-payout-button')), findsNothing);
    expect(find.byKey(const Key('nogm-eid-switch')), findsNothing);
  });

  testWidgets('toggling the Eid switch writes eidAttendanceEnabled', (t) async {
    await pump(t, _user('PR'), NogmRepository(firestore: fs));
    await t.tap(find.byKey(const Key('nogm-eid-switch')));
    await t.pumpAndSettle();
    expect(
      (await fs
          .collection('nogmSeasons')
          .doc('2026')
          .get())['eidAttendanceEnabled'],
      isTrue,
    );
  });

  testWidgets('switching Eid on notifies the children, off does not', (
    t,
  ) async {
    await pump(t, _user('PR'), NogmRepository(firestore: fs));
    await t.tap(find.byKey(const Key('nogm-eid-switch')));
    await t.pumpAndSettle();
    expect(sentTitles, hasLength(1));
    expect(sentTitles.single, contains('قداس العيد'));
    await t.tap(find.byKey(const Key('nogm-eid-switch')));
    await t.pumpAndSettle();
    expect(sentTitles, hasLength(1));
  });

  testWidgets('a night has a reminder button that notifies the children', (
    t,
  ) async {
    await fs
        .collection('nogmNights')
        .doc('n1')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'سهرة كيهك الأولى',
            stars: 3,
            coupons: 1,
            kind: 'night',
          ).toMap(),
        );
    await pump(t, _user('PR'), NogmRepository(firestore: fs));
    await t.tap(find.byKey(const Key('nogm-remind-n1')));
    await t.pumpAndSettle();
    expect(sentTitles.single, contains('سهرة كيهك الأولى'));
  });

  testWidgets('adding a new hymn notifies the children', (t) async {
    await pump(t, _user('PR'), NogmRepository(firestore: fs));
    await t.tap(find.text('إضافة لحن'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'تين ثينو');
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(sentTitles, hasLength(1));
    expect(sentTitles.single, contains('لحن جديد'));
  });

  testWidgets('editing an existing hymn does not notify again', (t) async {
    await fs.collection('nogmHymns').doc('h1').set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'تين ثينو',
            stars: 3,
            coupons: 1,
            kind: 'hymn',
          ).toMap(),
        );
    await pump(t, _user('PR'), NogmRepository(firestore: fs));
    await t.tap(find.text('تين ثينو'));
    await t.pumpAndSettle();
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(sentTitles, isEmpty);
  });

  testWidgets('payout asks for confirmation and calls the repository once', (
    t,
  ) async {
    final repo = _SpyRepo(fs, const NogmPayoutResult(paid: 3));
    await pump(t, _user('PR'), repo);
    await t.tap(find.byKey(const Key('nogm-payout-button')));
    await t.pumpAndSettle();
    expect(repo.payoutCalls, 0, reason: 'must wait for the confirmation');
    await t.tap(find.byKey(const Key('nogm-payout-confirm')));
    await t.pumpAndSettle();
    expect(repo.payoutCalls, 1);
    expect(repo.markCalls, 1);
    expect(
      (await fs.collection('nogmSeasons').doc('2026').get())['couponsPaidOut'],
      isTrue,
    );
  });

  testWidgets('cancelling the confirmation pays nothing', (t) async {
    final repo = _SpyRepo(fs, const NogmPayoutResult(paid: 3));
    await pump(t, _user('PR'), repo);
    await t.tap(find.byKey(const Key('nogm-payout-button')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nogm-payout-cancel')));
    await t.pumpAndSettle();
    expect(repo.payoutCalls, 0);
  });

  testWidgets('a payout with failures does not mark the season paid', (
    t,
  ) async {
    final repo = _SpyRepo(fs, const NogmPayoutResult(paid: 2, failed: 1));
    await pump(t, _user('PR'), repo);
    await t.tap(find.byKey(const Key('nogm-payout-button')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nogm-payout-confirm')));
    await t.pumpAndSettle();
    expect(repo.payoutCalls, 1);
    expect(repo.markCalls, 0);
    expect(
      (await fs.collection('nogmSeasons').doc('2026').get())['couponsPaidOut'],
      isFalse,
    );
  });

  testWidgets('shows max attainable stars and the 80% suggestion', (t) async {
    await fs
        .collection('nogmHymns')
        .doc('h')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'لحن',
            stars: 50,
            coupons: 1,
            kind: 'hymn',
          ).toMap(),
        );
    await fs
        .collection('nogmNights')
        .doc('n')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'سهرة',
            stars: 50,
            coupons: 1,
            kind: 'night',
          ).toMap(),
        );
    await pump(t, _user('PR'), NogmRepository(firestore: fs));
    expect(find.textContaining('100'), findsWidgets); // max = 100
    expect(find.byKey(const Key('nogm-suggested-target')), findsOneWidget);
    expect(
      (t.widget(find.byKey(const Key('nogm-suggested-target'))) as Text).data,
      contains('80'),
    );
  });
}
