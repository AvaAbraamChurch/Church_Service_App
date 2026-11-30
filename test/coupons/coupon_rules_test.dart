// ignore_for_file: subtype_of_sealed_class
import 'dart:async';

import 'package:church/core/repositories/local_points_repository.dart';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

class _Net implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      [ConnectivityResult.wifi];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeLocal implements LocalPointsRepository {
  final List<Map<String, dynamic>> saved = [];
  @override
  Future<String> savePendingTransaction({
    required String userId,
    required int points,
    required String type,
    required String reason,
    String? orderId,
    String? adjustedBy,
  }) async {
    saved.add({'userId': userId, 'points': points, 'type': type});
    return 'k${saved.length}';
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _NoopNotifier extends CouponNotifier {
  @override
  Future<void> notify({
    required String userId,
    required int delta,
    required String reason,
    required int newBalance,
  }) async {}
}

/// Firestore whose transactions never complete in time.
class _TimeoutFirestore extends FakeFirebaseFirestore {
  @override
  Future<T> runTransaction<T>(TransactionHandler<T> transactionHandler,
          {Duration timeout = const Duration(seconds: 30),
          int maxAttempts = 5}) =>
      Future<T>.error(TimeoutException('simulated'));
}

class _ScriptedService extends CouponPointsService {
  _ScriptedService(FirebaseFirestore f, LocalPointsRepository l)
      : super(
            firestore: f,
            localRepo: l,
            connectivity: _Net(),
            notifier: _NoopNotifier());
  @override
  Future<void> setPoints(
      String userId, int pointsToAdjust, String reason, String adjustedBy) {
    switch (userId) {
      case 'capped':
        throw const CouponWeeklyLimitException(
            cap: 100, alreadyGiven: 98, requested: 5);
      case 'poor':
        throw const CouponInsufficientBalanceException(
            balance: 3, requested: -5);
      case 'missing':
        throw const CouponChildNotFoundException(userId: 'missing');
    }
    return Future.value();
  }
}

/// Fails only the first `users` lookup (the pre-read) with [error]; every
/// later access (the transaction) uses the real fake store.
class _PreReadFailsFirestore extends FakeFirebaseFirestore {
  _PreReadFailsFirestore(this.error);
  final Object error;
  bool armed = false;
  bool _failed = false;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    if (armed && path == 'users' && !_failed) {
      _failed = true;
      return _FailingCollection(error);
    }
    return super.collection(path);
  }
}

class _FailingCollection implements CollectionReference<Map<String, dynamic>> {
  _FailingCollection(this.error);
  final Object error;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FailingDoc(error);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FailingDoc implements DocumentReference<Map<String, dynamic>> {
  _FailingDoc(this.error);
  final Object error;
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      Future.error(error);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Transactions fail with a Firestore error code.
class _TxnErrorFirestore extends FakeFirebaseFirestore {
  _TxnErrorFirestore(this.code);
  final String code;
  @override
  Future<T> runTransaction<T>(TransactionHandler<T> transactionHandler,
          {Duration timeout = const Duration(seconds: 30),
          int maxAttempts = 5}) =>
      Future<T>.error(FirebaseException(plugin: 'cloud_firestore', code: code));
}

void main() {
  late FakeFirebaseFirestore fs;
  late _FakeLocal local;

  Future<void> seed(FakeFirebaseFirestore f) async {
    for (final e in {'ok': 40, 'capped': 40, 'poor': 3, 'c1': 3}.entries) {
      await f.collection('users').doc(e.key).set(
          {'userClass': 'X', 'gender': 'M', 'couponPoints': e.value});
    }
    await f.collection('pointsTransactions').add({
      'userId': 'capped',
      'userClass': 'X',
      'userGender': 'M',
      'type': 'MANUAL_ADDITION',
      'points': 98,
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  setUp(() async {
    fs = FakeFirebaseFirestore();
    local = _FakeLocal();
    await seed(fs);
  });

  CouponPointsService svc([FirebaseFirestore? f]) => CouponPointsService(
      firestore: f ?? fs,
      localRepo: local,
      connectivity: _Net(),
      notifier: _NoopNotifier());

  test('deduction beyond balance throws and queues nothing', () async {
    await expectLater(
        svc().setPoints('c1', -5, 'r', 'sv1'),
        throwsA(isA<CouponInsufficientBalanceException>()
            .having((e) => e.balance, 'balance', 3)
            .having((e) => e.requested, 'requested', -5)));
    expect(local.saved, isEmpty);
    expect((await fs.collection('users').doc('c1').get())['couponPoints'], 3);
  });

  test('unknown child throws not found', () async {
    await expectLater(
        svc().setPoints('ghost', 5, 'r', 'sv1'),
        throwsA(isA<CouponChildNotFoundException>()
            .having((e) => e.userId, 'userId', 'ghost')));
    await expectLater(svc().setPoints('ghost', -5, 'r', 'sv1'),
        throwsA(isA<CouponChildNotFoundException>()));
    expect(local.saved, isEmpty);
  });

  test('weekly cap still throws', () async {
    await expectLater(svc().setPoints('capped', 5, 'r', 'sv1'),
        throwsA(isA<CouponWeeklyLimitException>()));
    expect(local.saved, isEmpty);
  });

  test('transaction timeout still queues', () async {
    final tf = _TimeoutFirestore();
    await seed(tf);
    await svc(tf).setPoints('ok', 5, 'r', 'sv1');
    expect(local.saved.length, 1);
    expect(local.saved.single['userId'], 'ok');
  });

  test('bulk reports reasons per child', () async {
    // One delta cannot produce both a cap and an insufficient-balance
    // failure on real data, so drive setPoints per child.
    final r = await _ScriptedService(fs, local).bulkSetPoints(
        ['ok', 'capped', 'poor', 'missing'], 5, 'r', 'sv1');
    expect(r['successCount'], 1);
    expect(r['failCount'], 3);
    expect(r['failureReasons'], {
      'capped': 'weekly_limit',
      'poor': 'insufficient_balance',
      'missing': 'not_found'
    });
  });

  test('bulk reports insufficient balance reason', () async {
    final r = await svc().bulkSetPoints(
        ['ok', 'capped', 'poor', 'missing'], -4, 'r', 'sv1');
    expect(r['successCount'], 2); // ok (40) and capped (40) can be debited
    expect(r['failureReasons'],
        {'poor': 'insufficient_balance', 'missing': 'not_found'});
  });

  test('pre-read failure skips pre-checks and the transaction succeeds',
      () async {
    final f = _PreReadFailsFirestore(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await seed(f);
    f.armed = true;
    await svc(f).setPoints('ok', 5, 'r', 'sv1');
    expect(local.saved, isEmpty);
    expect((await f.collection('users').doc('ok').get())['couponPoints'], 45);
  });

  test('pre-read failure still lets the transaction reject a missing child',
      () async {
    final f = _PreReadFailsFirestore(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'))
      ..armed = true;
    await expectLater(svc(f).setPoints('ghost', 5, 'r', 'sv1'),
        throwsA(isA<CouponChildNotFoundException>()));
    expect(local.saved, isEmpty);
  });

  test('permission-denied is rethrown and not queued', () async {
    final f = _TxnErrorFirestore('permission-denied');
    await seed(f);
    await expectLater(
        svc(f).setPoints('ok', 5, 'r', 'sv1'),
        throwsA(isA<FirebaseException>()
            .having((e) => e.code, 'code', 'permission-denied')));
    expect(local.saved, isEmpty);
  });

  test('other firestore errors are queued', () async {
    final f = _TxnErrorFirestore('unavailable');
    await seed(f);
    await svc(f).setPoints('ok', 5, 'r', 'sv1');
    expect(local.saved.length, 1);
  });
}
