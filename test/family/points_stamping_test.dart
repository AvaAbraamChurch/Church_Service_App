import 'dart:io';

import 'package:church/core/repositories/bible_session_repository.dart';
import 'package:church/core/repositories/competitions_repository.dart';
import 'package:church/core/repositories/local_points_repository.dart';
import 'package:church/core/repositories/order_repository.dart';
import 'package:church/core/models/store/order_model.dart';
import 'package:church/core/models/bible/bible_session_model.dart';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/core/services/points_sync_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

class _Online implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      [ConnectivityResult.wifi];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeLocal implements LocalPointsRepository {
  final List<Map<String, dynamic>> items;
  _FakeLocal([List<Map<String, dynamic>>? items]) : items = items ?? [];
  @override
  List<Map<String, dynamic>> getPendingTransactions() => List.of(items);
  @override
  Future<void> deletePending(String key) async =>
      items.removeWhere((e) => e['key'] == key);
  @override
  Future<void> incrementRetryCount(String key) async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _noopSender({
  required String userId,
  required String title,
  required String body,
  required Map<String, String> data,
  required String type,
  List<String>? fcmTokens,
}) async {}

void main() {
  late FakeFirebaseFirestore fs;

  setUp(() async {
    fs = FakeFirebaseFirestore();
    // Legacy-shaped child: `class` key not used here, gender as Arabic word.
    await fs.collection('users').doc('u1').set({
      'userClass': ' X ',
      'gender': 'M',
      'couponPoints': 50,
    });
    await fs.collection('users').doc('u2').set({
      'class': 'Legacy',
      'gender': 'أنثى',
      'couponPoints': 0,
    });
  });

  Future<Map<String, dynamic>> onlyTx() async {
    final s = await fs.collection('pointsTransactions').get();
    expect(s.docs, hasLength(1));
    return s.docs.single.data();
  }

  CouponPointsService svc() =>
      CouponPointsService(
          firestore: fs,
          localRepo: _FakeLocal(),
          connectivity: _Online(),
          notifier: CouponNotifier(firestore: fs, sender: _noopSender));

  test('setPoints stamps manual transaction', () async {
    await svc().setPoints('u1', 5, 'القداس', 'sv1');
    final tx = await onlyTx();
    expect(tx['userClass'], 'X');
    expect(tx['userGender'], 'M');
    expect(tx['type'], 'MANUAL_ADDITION');
  });

  test('setPoints stamps legacy class / arabic gender', () async {
    await svc().setPoints('u2', 3, 'r', 'sv1');
    final tx = await onlyTx();
    expect(tx['userClass'], 'Legacy');
    expect(tx['userGender'], 'F');
  });

  test('addPoints with orderId stamps', () async {
    await svc().addPoints('u1', 5, orderId: 'o1');
    final tx = await onlyTx();
    expect(tx['userClass'], 'X');
    expect(tx['userGender'], 'M');
    expect(tx['type'], 'ADDITION');
  });

  test('deductPoints with orderId stamps', () async {
    await svc().deductPoints('u1', 5, orderId: 'o1');
    final tx = await onlyTx();
    expect(tx['userClass'], 'X');
    expect(tx['userGender'], 'M');
    expect(tx['type'], 'DEDUCTION');
  });

  test('sync of pending manual transaction stamps', () async {
    final local = _FakeLocal([
      {
        'key': 'k1',
        'userId': 'u1',
        'points': 4,
        'type': 'MANUAL_ADDITION',
        'reason': 'r',
        'orderId': null,
        'adjustedBy': 'sv1',
        'createdAt': DateTime(2026).toIso8601String(),
      }
    ]);
    final r = await PointsSyncService(
            firestore: fs,
            localRepo: local,
            connectivity: _Online(),
            notifier: CouponNotifier(firestore: fs, sender: _noopSender))
        .syncPendingTransactions();
    expect(r['synced'], 1);
    final tx = await onlyTx();
    expect(tx['userClass'], 'X');
    expect(tx['userGender'], 'M');
  });

  test('order refund transaction is stamped with the buyer family', () async {
    await fs.collection('orders').doc('o1').set({
      'userId': 'u1',
      'status': 'pending',
      'items': [],
      'metadata': {'paidWithPoints': true, 'pointsDeducted': 7},
    });
    await OrderRepository(firestore: fs)
        .updateOrderStatus('o1', OrderStatus.cancelled);
    final tx = await onlyTx();
    expect(tx['type'], 'REFUND');
    expect(tx['userClass'], 'X');
    expect(tx['userGender'], 'M');
  });

  test('competition reward transaction is stamped', () async {
    await CompetitionsRepository(firestore: fs).submitResultWithReward(
      userId: 'u2',
      competitionId: 'c1',
      score: 3,
      totalQuestions: 5,
      correctAnswers: 3,
    );
    final tx = await onlyTx();
    expect(tx['userClass'], 'Legacy');
    expect(tx['userGender'], 'F');
  });

  test('bible session attendance transaction is stamped', () async {
    await fs
        .collection('bibleSessions')
        .doc('s1')
        .collection('participants')
        .doc('u1')
        .set({'userType': 'CH', 'pointsAwarded': false});
    final ok = await BibleSessionRepository(firestore: fs).awardAttendance(
      session: const BibleSessionModel(
        id: 's1',
        title: 't',
        hostId: 'h',
        hostName: 'H',
        targetClasses: [],
        status: BibleSessionModel.live,
        bookId: 'gen',
        chapter: 1,
        pointsPerChild: 2,
      ),
      childId: 'u1',
      awardedBy: 'sv1',
    );
    expect(ok, isTrue);
    final tx = await onlyTx();
    expect(tx['userClass'], 'X');
    expect(tx['userGender'], 'M');
  });

  test('no unstamped pointsTransactions write sites remain', () {
    // Guard: every file writing a pointsTransactions doc must reference
    // FamilyScope (or the TS helper for the edge function).
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final f in files) {
      final src = f.readAsStringSync();
      if (!src.contains("collection('pointsTransactions')")) continue;
      if (!RegExp(r"\.(set|create)\(").hasMatch(src)) continue;
      if (f.path.contains('points_history_screen')) continue;
      expect(src.contains('FamilyScope'), isTrue,
          reason: '${f.path} writes pointsTransactions without FamilyScope');
    }
  });
}
