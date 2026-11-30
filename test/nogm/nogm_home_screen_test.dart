import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_quiz_repository.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/modules/Home/Nogm/nogm_celebration_store.dart';
import 'package:church/modules/Home/Nogm/nogm_home_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _u(
  String type, {
  String id = 'c1',
  String cls = 'X',
  bool admin = false,
}) => UserModel.fromMap({
  'fullName': 'U',
  'userType': type,
  'userClass': cls,
  'gender': 'M',
  'isAdmin': admin,
}, id: id);

void main() {
  late FakeFirebaseFirestore fs;

  Future<void> pump(
    WidgetTester t,
    UserModel u, {
    NogmCelebrationStore? store,
  }) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox()); // fresh state per pump
    await t.pumpWidget(
      MaterialApp(
        home: NogmHomeScreen(
          user: u,
          repository: NogmRepository(firestore: fs),
          quizRepository: NogmQuizRepository(firestore: fs),
          celebrationStore: store ?? MemoryCelebrationStore(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  setUp(() async {
    fs = FakeFirebaseFirestore();
    await fs.collection('nogmSeasons').doc('2026').set({
      'title': 'نجم الميلاد 2026',
      'isActive': true,
      'starTarget': 100,
      'eidAttendanceEnabled': false,
    });
    await fs
        .collection('nogmHymns')
        .doc('h1')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'لحن أ',
            stars: 4,
            coupons: 2,
            kind: 'hymn',
          ).toMap(),
        );
    await fs
        .collection('nogmHymns')
        .doc('h2')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'لحن ب',
            stars: 4,
            coupons: 2,
            kind: 'hymn',
          ).toMap(),
        );
    await fs
        .collection('nogmNights')
        .doc('n1')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'سهرة ١',
            stars: 3,
            coupons: 1,
            kind: 'night',
          ).toMap(),
        );
    await fs
        .collection('nogmNights')
        .doc('e1')
        .set(
          const NogmItem(
            id: '',
            seasonId: '2026',
            title: 'قداس العيد',
            stars: 5,
            coupons: 3,
            kind: 'eid',
          ).toMap(),
        );
    await fs.collection('nogmProgress').doc('2026_c1').set({
      'seasonId': '2026',
      'userId': 'c1',
      'userClass': 'X',
      'userGender': 'M',
      'starPoints': 50,
      'pendingCoupons': 7,
      'starReached': false,
    });
    await fs.collection('nogmEvents').doc('2026_hymn_h1_c1').set({
      'seasonId': '2026',
      'userId': 'c1',
      'type': 'hymn',
      'itemId': 'h1',
      'userClass': 'X',
      'userGender': 'M',
    });
    await fs.collection('nogmQuizzes').doc('q1').set({
      'seasonId': '2026',
      'week': 1,
      'title': 'مسابقة الأسبوع الأول',
      'targetClasses': ['X'],
      'questions': [],
      'durationSec': 60,
      'baseStars': 10,
      'baseCoupons': 5,
      'firstBonusPercent': 0,
      'opensAt': Timestamp.fromDate(
        DateTime.now().subtract(const Duration(days: 1)),
      ),
      'closesAt': Timestamp.fromDate(
        DateTime.now().add(const Duration(days: 1)),
      ),
    });
    await fs.collection('nogmQuizzes').doc('q2').set({
      'seasonId': '2026',
      'week': 2,
      'title': 'مسابقة فصل تاني',
      'targetClasses': ['Y'],
      'questions': [],
      'durationSec': 60,
      'baseStars': 10,
      'baseCoupons': 5,
      'firstBonusPercent': 0,
    });
  });

  testWidgets('a child sees the path, coupon line and hymn status', (t) async {
    await pump(t, _u('CH'));
    expect(find.textContaining('50 / 100'), findsWidgets);
    expect(find.byKey(const Key('nogm-current-2')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('nogm-coupons-line')),
        matching: find.text('كوبونات هتاخدها في آخر الموسم: 7'),
      ),
      findsOneWidget,
    );
    await t.scrollUntilVisible(find.byKey(const Key('nogm-tab-hymns')), 300);
    await t.tap(find.byKey(const Key('nogm-tab-hymns')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('nogm-todo-h2')), 300);
    expect(find.byKey(const Key('nogm-done-h1')), findsOneWidget);
    expect(find.byKey(const Key('nogm-todo-h2')), findsOneWidget);
  });

  testWidgets('Eid attendance is hidden until the admin enables it', (t) async {
    await pump(t, _u('CH'));
    await t.tap(find.byKey(const Key('nogm-tab-attendance')));
    await t.pumpAndSettle();
    expect(find.text('سهرة ١'), findsOneWidget);
    expect(find.text('قداس العيد'), findsNothing);

    await fs.collection('nogmSeasons').doc('2026').update({
      'eidAttendanceEnabled': true,
    });
    await t.pumpAndSettle();
    expect(find.text('قداس العيد'), findsOneWidget);
  });

  testWidgets('the quiz tab lists only quizzes for the child\'s class', (
    t,
  ) async {
    await pump(t, _u('CH'));
    await t.tap(find.byKey(const Key('nogm-tab-quiz')));
    await t.pumpAndSettle();
    expect(find.text('أسبوع 1: مسابقة الأسبوع الأول'), findsOneWidget);
    expect(find.textContaining('فصل تاني'), findsNothing);
  });

  testWidgets('no active season shows a notice', (t) async {
    await fs.collection('nogmSeasons').doc('2026').update({'isActive': false});
    await pump(t, _u('CH'));
    expect(find.byKey(const Key('nogm-no-season')), findsOneWidget);
  });

  testWidgets('staff get the marking entry; only admins get the admin entry', (
    t,
  ) async {
    await pump(t, _u('SV', id: 'sv1'));
    expect(find.byKey(const Key('nogm-open-servant')), findsOneWidget);
    expect(find.byKey(const Key('nogm-open-admin')), findsNothing);
    expect(find.byKey(const Key('nogm-open-leaderboard')), findsOneWidget);
    await pump(t, _u('PR', id: 'pr1'));
    expect(find.byKey(const Key('nogm-open-servant')), findsOneWidget);
    expect(find.byKey(const Key('nogm-open-admin')), findsOneWidget);
  });

  testWidgets('reaching the star celebrates once per season', (t) async {
    await fs.collection('nogmProgress').doc('2026_c1').update({
      'starPoints': 100,
      'starReached': true,
      'pendingCoupons': 25,
    });
    final store = MemoryCelebrationStore();
    await pump(t, _u('CH'), store: store);
    expect(find.byKey(const Key('nogm-badge-star')), findsOneWidget);
    await t.tap(find.byKey(const Key('nogm-badge-done')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('nogm-badge-star')), findsNothing);
    await pump(t, _u('CH'), store: store);
    expect(find.byKey(const Key('nogm-badge-star')), findsNothing);
  });
}
