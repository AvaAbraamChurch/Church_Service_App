import 'package:church/core/models/family_scope.dart';
import 'package:church/core/repositories/attendance_repository.dart';
import 'package:church/core/repositories/local_points_repository.dart';
import 'package:church/core/repositories/visit_repository.dart';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _x = FamilyScope(userClass: 'X', userGender: 'M');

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
  final day = DateTime(2026, 1, 2, 9);

  setUp(() async {
    fs = FakeFirebaseFirestore();
    Map<String, dynamic> att(String cls, String id) => {
          'userId': 'c1',
          'userName': 'Kid',
          'userType': 'child',
          'date': day.toIso8601String(),
          'status': 'present',
          'createdAt': day.toIso8601String(),
          'userClass': cls,
          'userGender': 'M',
        };
    await fs.collection('attendance').doc('ok').set(att('X', 'ok'));
    await fs.collection('attendance').doc('bad').set(att('Y', 'bad'));

    Map<String, dynamic> visit(String cls) => {
          'childId': 'c1',
          'servantsId': ['s1'],
          'childName': 'Kid',
          'servantsNames': ['S'],
          'userType': 'child',
          'date': Timestamp.fromDate(day),
          'visitType': 'home',
          'userClass': cls,
          'userGender': 'M',
        };
    await fs.collection('visits').doc('vok').set(visit('X'));
    await fs.collection('visits').doc('vbad').set(visit('Y'));

    await fs.collection('users').doc('c1').set(
        {'userClass': 'X', 'gender': 'M', 'couponPoints': 0});
  });

  test('attendance history excludes other-family docs', () async {
    final repo = AttendanceRepository(firestore: fs);
    final first =
        await repo.getAttendanceByUserIdStream('c1', scope: _x).first;
    expect(first.map((a) => a.id), ['ok']);
    final fut = await repo.getAttendanceByUserIdFuture('c1', scope: _x);
    expect(fut.map((a) => a.id), ['ok']);
  });

  test('attendance by user and date respects scope', () async {
    final repo = AttendanceRepository(firestore: fs);
    final r = await repo.getAttendanceByUserAndDate('c1', day, scope: _x);
    expect(r?.id, 'ok');
    await fs.collection('attendance').doc('ok').delete();
    expect(await repo.getAttendanceByUserAndDate('c1', day, scope: _x), isNull);
  });

  test('visits by child respects scope', () async {
    final repo = VisitRepository(firestore: fs);
    final s = await repo.getVisitsByChildIdStream('c1', scope: _x).first;
    expect(s.map((v) => v.id), ['vok']);
    final f = await repo.getVisitsByChildIdFuture('c1', scope: _x);
    expect(f.map((v) => v.id), ['vok']);
  });

  group('points', () {
    CouponPointsService svc() => CouponPointsService(
        firestore: fs,
        localRepo: _FakeLocal(),
        connectivity: _Online(),
        notifier: CouponNotifier(firestore: fs, sender: _noopSender));

    Future<void> tx(String cls, int pts) =>
        fs.collection('pointsTransactions').add({
          'userId': 'c1',
          'userClass': cls,
          'userGender': 'M',
          'type': 'MANUAL_ADDITION',
          'points': pts,
          'createdAt': Timestamp.fromDate(DateTime.now()),
        });

    test('weekly net manual points counts only scoped docs', () async {
      await tx('X', 30);
      await tx('Y', 50);
      expect(await svc().weeklyNetManualPoints('c1', scope: _x), 30);
    });

    test('setPoints cap check ignores other-family docs', () async {
      await tx('Y', 90);
      await svc().setPoints('c1', 50, 'r', 'sv'); // would exceed 100 unscoped
      final u = await fs.collection('users').doc('c1').get();
      expect(u.data()!['couponPoints'], 50);
    });

    test('transaction history respects scope', () async {
      await tx('X', 30);
      await tx('Y', 50);
      final h = await svc().getUserTransactionHistory('c1', scope: _x);
      expect(h.map((e) => e['points']), [30]);
      final w = await svc().watchUserTransactions('c1', scope: _x).first;
      expect(w.map((e) => e['points']), [30]);
    });
  });
}
