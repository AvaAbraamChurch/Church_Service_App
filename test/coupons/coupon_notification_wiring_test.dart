import 'package:church/core/repositories/local_points_repository.dart';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/core/services/points_sync_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

class _Net implements Connectivity {
  _Net(this.online);
  final bool online;
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      [online ? ConnectivityResult.wifi : ConnectivityResult.none];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeLocal implements LocalPointsRepository {
  final List<Map<String, dynamic>> items;
  final List<Map<String, dynamic>> saved = [];
  _FakeLocal([List<Map<String, dynamic>>? items]) : items = items ?? [];
  @override
  List<Map<String, dynamic>> getPendingTransactions() => List.of(items);
  @override
  Future<void> deletePending(String key) async =>
      items.removeWhere((e) => e['key'] == key);
  @override
  Future<void> incrementRetryCount(String key) async {}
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

typedef _Call = ({String userId, int delta, String reason, int newBalance});

/// Records notify() calls without going through any push sender.
class _RecordingNotifier extends CouponNotifier {
  _RecordingNotifier({this.throws = false, this.delay = Duration.zero});
  final bool throws;
  final Duration delay;
  bool completed = false;
  final calls = <_Call>[];
  @override
  Future<void> notify({
    required String userId,
    required int delta,
    required String reason,
    required int newBalance,
  }) async {
    calls.add((
      userId: userId,
      delta: delta,
      reason: reason,
      newBalance: newBalance
    ));
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    completed = true;
    if (throws) throw StateError('boom');
  }
}

void main() {
  late FakeFirebaseFirestore fs;
  late _RecordingNotifier notifier;
  late _FakeLocal local;

  setUp(() async {
    fs = FakeFirebaseFirestore();
    notifier = _RecordingNotifier();
    local = _FakeLocal();
    for (final id in ['c1', 'c2', 'c3']) {
      await fs.collection('users').doc(id).set({
        'userClass': 'X',
        'gender': 'M',
        'couponPoints': 40,
      });
    }
  });

  CouponPointsService svc({bool online = true}) => CouponPointsService(
      firestore: fs,
      localRepo: local,
      connectivity: _Net(online),
      notifier: notifier);

  test('setPoints addition notifies once with new balance', () async {
    await svc().setPoints('c1', 5, 'القداس', 'sv1');
    await pumpEventQueue();
    expect(notifier.calls, [
      (userId: 'c1', delta: 5, reason: 'القداس', newBalance: 45),
    ]);
  });

  test('setPoints deduction notifies with negative delta', () async {
    await svc().setPoints('c1', -10, 'خصم', 'sv1');
    await pumpEventQueue();
    expect(notifier.calls, [
      (userId: 'c1', delta: -10, reason: 'خصم', newBalance: 30),
    ]);
  });

  test('rejected setPoints does not notify', () async {
    await fs.collection('pointsTransactions').add({
      'userId': 'c1',
      'userClass': 'X',
      'userGender': 'M',
      'type': 'MANUAL_ADDITION',
      'points': 98,
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });
    await expectLater(svc().setPoints('c1', 5, 'r', 'sv1'),
        throwsA(isA<CouponWeeklyLimitException>()));
    await expectLater(svc().setPoints('c2', -100, 'r', 'sv1'),
        throwsA(isA<CouponInsufficientBalanceException>()));
    await pumpEventQueue();
    expect(notifier.calls, isEmpty);
  });

  test('offline setPoints does not notify', () async {
    await svc(online: false).setPoints('c1', 5, 'r', 'sv1');
    await pumpEventQueue();
    expect(local.saved, hasLength(1));
    expect(notifier.calls, isEmpty);
  });

  test('sync notifies with synced balance', () async {
    local.items.add({
      'key': 'k1',
      'userId': 'c1',
      'points': 5,
      'type': 'MANUAL_ADDITION',
      'reason': 'r',
      'orderId': null,
      'adjustedBy': 'sv1',
    });
    final r = await PointsSyncService(
            firestore: fs,
            localRepo: local,
            connectivity: _Net(true),
            notifier: notifier)
        .syncPendingTransactions();
    await pumpEventQueue();
    expect(r['synced'], 1);
    expect(notifier.calls, [
      (userId: 'c1', delta: 5, reason: 'r', newBalance: 45),
    ]);
  });

  Map<String, dynamic> manualItem() => {
        'key': 'k1',
        'userId': 'c1',
        'points': 5,
        'type': 'MANUAL_ADDITION',
        'reason': 'r',
        'orderId': null,
        'adjustedBy': 'sv1',
      };

  test('sync waits for notifications before completing', () async {
    notifier = _RecordingNotifier(delay: const Duration(milliseconds: 200));
    local.items.add(manualItem());
    final r = await PointsSyncService(
            firestore: fs,
            localRepo: local,
            connectivity: _Net(true),
            notifier: notifier)
        .syncPendingTransactions();
    expect(notifier.completed, isTrue);
    expect(r['synced'], 1);
    expect(r['success'], isTrue);
  });

  test('slow notifier does not block sync beyond the timeout', () async {
    notifier = _RecordingNotifier(delay: const Duration(seconds: 5));
    local.items.add(manualItem());
    final sw = Stopwatch()..start();
    final r = await PointsSyncService(
            firestore: fs,
            localRepo: local,
            connectivity: _Net(true),
            notifier: notifier,
            notifyTimeout: const Duration(milliseconds: 50))
        .syncPendingTransactions();
    sw.stop();
    expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
    expect(notifier.completed, isFalse);
    expect(r['synced'], 1);
    expect(r['success'], isTrue);
  });

  test('throwing notifier does not fail sync', () async {
    notifier = _RecordingNotifier(throws: true);
    local.items.add(manualItem());
    final r = await PointsSyncService(
            firestore: fs,
            localRepo: local,
            connectivity: _Net(true),
            notifier: notifier)
        .syncPendingTransactions();
    expect(notifier.calls, hasLength(1));
    expect(r['synced'], 1);
    expect(r['failed'], 0);
    expect(r['success'], isTrue);
  });

  test('sync does not notify non-manual pending items', () async {
    local.items.add({
      'key': 'k1',
      'userId': 'c1',
      'points': 5,
      'type': 'ADDITION',
      'reason': 'Order cashback',
      'orderId': 'o1',
      'adjustedBy': null,
    });
    final r = await PointsSyncService(
            firestore: fs,
            localRepo: local,
            connectivity: _Net(true),
            notifier: notifier)
        .syncPendingTransactions();
    await pumpEventQueue();
    expect(r['synced'], 1);
    expect(notifier.calls, isEmpty);
  });

  test('bulk sends one notification per successful child', () async {
    await fs.collection('pointsTransactions').add({
      'userId': 'c2',
      'userClass': 'X',
      'userGender': 'M',
      'type': 'MANUAL_ADDITION',
      'points': 98,
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });
    await fs.collection('users').doc('c3').update({'couponPoints': 7});
    final r = await svc().bulkSetPoints(['c1', 'c2', 'c3'], 5, 'r', 'sv1');
    await pumpEventQueue();
    expect(r['successCount'], 2);
    expect(r['failedUserIds'], ['c2']);
    expect(notifier.calls, [
      (userId: 'c1', delta: 5, reason: 'r', newBalance: 45),
      (userId: 'c3', delta: 5, reason: 'r', newBalance: 12),
    ]);
  });

  test('notifier failure does not fail setPoints', () async {
    notifier = _RecordingNotifier(throws: true);
    await svc().setPoints('c1', 5, 'r', 'sv1');
    await pumpEventQueue();
    final txs = await fs.collection('pointsTransactions').get();
    expect(txs.docs, hasLength(1));
    expect(notifier.calls, hasLength(1));
  });
}
