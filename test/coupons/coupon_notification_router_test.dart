import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:church/core/services/coupon_notification_router.dart';
import 'package:church/core/models/family_scope.dart';

/// Stand-in for PointsHistoryScreen (which needs initialized Firebase).
class _Stub extends StatelessWidget {
  const _Stub(
      {required this.childId, required this.childName, required this.scope});
  final String childId;
  final String childName;
  final FamilyScope scope;
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('history'));
}

void main() {
  late FakeFirebaseFirestore db;
  late GlobalKey<NavigatorState> key;

  setUp(() async {
    db = FakeFirebaseFirestore();
    key = GlobalKey<NavigatorState>();
    await db.collection('users').doc('c1').set({
      'fullName': 'مينا',
      'userClass': 'أسرة 1',
      'gender': 'M',
    });
  });

  Future<void> pumpApp(WidgetTester t) async {
    await t.pumpWidget(MaterialApp(
      navigatorKey: key,
      home: const Scaffold(body: Text('home')),
    ));
  }

  CouponNotificationRouter router(String? uid) => CouponNotificationRouter(
        navigatorKey: key,
        firestore: db,
        currentUid: () => uid,
        screenBuilder: (id, name, scope) =>
            _Stub(childId: id, childName: name, scope: scope),
      );

  test('isCouponUpdate', () {
    expect(CouponNotificationRouter.isCouponUpdate({'type': 'coupon_update'}),
        isTrue);
    expect(CouponNotificationRouter.isCouponUpdate({'screen': 'points_history'}),
        isTrue);
    expect(CouponNotificationRouter.isCouponUpdate({'type': 'message'}),
        isFalse);
  });

  testWidgets('router opens _Stub for signed-in child',
      (t) async {
    await pumpApp(t);
    await router('c1').open({'screen': 'points_history', 'userId': 'c1'});
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    final f = find.byType(_Stub);
    expect(f, findsOneWidget);
    expect(t.widget<_Stub>(f).childId, 'c1');
    expect(t.widget<_Stub>(f).childName, 'مينا');
    expect(t.widget<_Stub>(f).scope.userClass, 'أسرة 1');
    expect(t.widget<_Stub>(f).scope.userGender, 'M');
  });

  testWidgets('router ignores non-coupon data', (t) async {
    await pumpApp(t);
    await router('c1').open({'type': 'message'});
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(_Stub), findsNothing);
  });

  testWidgets('router ignores when signed-in user differs', (t) async {
    await pumpApp(t);
    await router('c1')
        .open({'screen': 'points_history', 'userId': 'other'});
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(_Stub), findsNothing);
  });

  testWidgets('router ignores when signed out', (t) async {
    await pumpApp(t);
    await router(null).open({'screen': 'points_history'});
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(_Stub), findsNothing);
  });

  testWidgets('router does nothing when user doc missing', (t) async {
    await pumpApp(t);
    await router('ghost').open({'screen': 'points_history'});
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(_Stub), findsNothing);
  });

  group('pending cold-start link', () {
    setUp(() => CouponNotificationRouter.takePending());

    test('stored and consumed exactly once', () {
      CouponNotificationRouter.setPending({'screen': 'points_history'});
      expect(CouponNotificationRouter.hasPending, isTrue);
      expect(CouponNotificationRouter.takePending(),
          {'screen': 'points_history'});
      expect(CouponNotificationRouter.takePending(), isNull);
      expect(CouponNotificationRouter.hasPending, isFalse);
    });

    testWidgets('openPending opens once; nothing pending does nothing',
        (t) async {
      await pumpApp(t);
      await router('c1').openPending();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(_Stub), findsNothing);

      CouponNotificationRouter.setPending({'screen': 'points_history'});
      await router('c1').openPending();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(_Stub), findsOneWidget);
      key.currentState!.pop();
      await t.pumpAndSettle();
      await router('c1').openPending();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(_Stub), findsNothing);
    });
  });

  group('local payload', () {
    test('encode/parse with userId', () {
      expect(CouponNotificationRouter.payloadFor('u1'), 'coupon_update:u1');
      expect(CouponNotificationRouter.payloadFor(null), 'coupon_update');
      expect(CouponNotificationRouter.dataFromPayload('coupon_update:u1'),
          {'type': 'coupon_update', 'userId': 'u1'});
      expect(CouponNotificationRouter.dataFromPayload('coupon_update'),
          {'type': 'coupon_update'});
    });

    test('non-coupon payloads are ignored', () {
      expect(CouponNotificationRouter.dataFromPayload(null), isNull);
      expect(CouponNotificationRouter.dataFromPayload('chat/123'), isNull);
    });

    testWidgets('payload userId mismatch does not navigate', (t) async {
      await pumpApp(t);
      await router('c1').open(
          CouponNotificationRouter.dataFromPayload('coupon_update:other')!);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(_Stub), findsNothing);
    });
  });
}
