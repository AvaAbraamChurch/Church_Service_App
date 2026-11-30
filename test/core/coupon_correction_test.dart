import 'package:church/core/models/family_scope.dart';
import 'package:church/core/repositories/local_points_repository.dart';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

class _Online implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.wifi,
  ];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Local extends LocalPointsRepository {}

class _Notifier implements CouponNotifier {
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

void main() {
  late FakeFirebaseFirestore fs;
  late CouponPointsService svc;

  setUp(() async {
    fs = FakeFirebaseFirestore();
    svc = CouponPointsService(
      firestore: fs,
      localRepo: _Local(),
      connectivity: _Online(),
      notifier: _Notifier(),
    );
    await fs.collection('users').doc('c1').set({
      'userClass': 'X',
      'gender': 'M',
      'couponPoints': 100,
    });
    // The child already received the weekly cap of 100 this week.
    await fs.collection('pointsTransactions').add({
      'userId': 'c1',
      'userClass': 'X',
      'userGender': 'M',
      'type': 'MANUAL_ADDITION',
      'points': 100,
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });
  });

  test('a normal award over the weekly cap is refused', () async {
    expect(
      () => svc.setPoints('c1', 5, 'القداس', 's1'),
      throwsA(isA<CouponWeeklyLimitException>()),
    );
  });

  test('a correction skips the weekly cap and is logged as such', () async {
    await svc.setPoints('c1', 5, 'تصحيح: القداس', 's1', correction: true);
    final u = await fs.collection('users').doc('c1').get();
    expect(u['couponPoints'], 105);
    final tx = await fs
        .collection('pointsTransactions')
        .where('type', isEqualTo: 'MANUAL_CORRECTION')
        .get();
    expect(tx.docs, hasLength(1));
    expect(tx.docs.single['points'], 5);
  });

  test('corrections never count toward the weekly net', () async {
    await svc.setPoints('c1', 5, 'تصحيح: x', 's1', correction: true);
    final net = await svc.weeklyNetManualPoints(
      'c1',
      scope: const FamilyScope(userClass: 'X', userGender: 'M'),
    );
    expect(net, 100);
  });

  test('a correction cannot push the balance below zero', () async {
    expect(
      () => svc.setPoints('c1', -500, 'تصحيح: x', 's1', correction: true),
      throwsA(isA<CouponInsufficientBalanceException>()),
    );
  });
}
