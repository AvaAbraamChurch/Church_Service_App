import 'package:church/core/blocs/statistics/statistics_cubit.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore fs;
  final now = DateTime(2026, 11, 16, 12);

  Future<void> user(String id, String name, String type, String cls, String g) =>
      fs.collection('users').doc(id).set({
        'fullName': name,
        'userType': type,
        'userClass': cls,
        'gender': g,
      });

  UserModel viewer(String type, String cls, String g) => UserModel.fromMap({
        'fullName': 'V',
        'userType': type,
        'userClass': cls,
        'gender': g,
      }, id: 'viewer');

  Future<void> att(String uid, DateTime d,
      {String status = 'P', String type = 'القداس', String cls = 'X'}) =>
      fs.collection('attendance').add({
        'userId': uid,
        'userName': uid,
        'userType': 'child',
        'date': d.toIso8601String(),
        'status': status,
        'attendanceType': type,
        'createdAt': d.toIso8601String(),
        'userClass': cls,
        'userGender': 'M',
      });

  StatisticsCubit cubit(UserModel v) =>
      StatisticsCubit(viewer: v, firestore: fs, now: () => now);

  setUp(() async {
    fs = FakeFirebaseFirestore();
    await user('c1', 'مارك', 'CH', 'X', 'M');
    await user('c2', 'مينا', 'CH', 'X', 'M');
    await user('s1', 'خادم', 'SV', 'X', 'M');
    await user('c3', 'بيشوي', 'CH', 'Y', 'M');
  });

  test('servant loads own family current month', () async {
    await att('c1', DateTime(2026, 11, 6));
    await att('c2', DateTime(2026, 11, 6), status: 'A');
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    expect(c.state.loading, isFalse);
    expect(c.state.error, isNull);
    expect(c.state.families.length, 1);
    expect(c.state.year, 2026);
    expect(c.state.month, 11);
    expect(c.state.stats!.childCount, 2);
    expect(c.state.stats!.attendanceRate, 0.5); // 1 present / (2 kids * 1 day)
  });

  test('incomplete scope shows message', () async {
    await att('c1', DateTime(2026, 11, 6));
    final c = cubit(viewer('SV', '', 'M'));
    await c.load();
    expect(c.state.error, 'تعذر تحديد أسرتك');
    expect(c.state.stats, isNull);
    expect(c.state.loading, isFalse);
  });

  test('next disabled on current month', () async {
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    expect(c.state.canGoNext, isFalse);
    await c.nextMonth();
    expect(c.state.month, 11);
  });

  test('previous month reloads with that month stats', () async {
    await att('c1', DateTime(2026, 10, 4));
    await att('c1', DateTime(2026, 11, 6));
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    await c.previousMonth();
    expect(c.state.month, 10);
    expect(c.state.canGoNext, isTrue);
    expect(c.state.stats!.rows.firstWhere((r) => r.child.id == 'c1')
        .presentByType['القداس'], 1);
    expect(c.state.stats!.attendanceRate, 0.5); // 1 present / (2 kids * 1 day)
    await c.nextMonth();
    expect(c.state.month, 11);
    expect(c.state.canGoNext, isFalse);
  });

  test('available months from earliest record', () async {
    await att('c1', DateTime(2026, 9, 12));
    await att('c1', DateTime(2026, 11, 6));
    await att('c3', DateTime(2025, 1, 6), cls: 'Y'); // other family
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    expect(c.state.availableMonths, [(2026, 11), (2026, 10), (2026, 9)]);
    await c.selectMonth(2026, 9);
    expect(c.state.month, 9);
  });

  test('non-priest setUserType ignored', () async {
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    await c.setUserType('SV');
    expect(c.state.userType, 'CH');
    expect(c.state.stats!.childCount, 2);
  });

  test('priest user type SV lists servants of the family', () async {
    final c = cubit(viewer('PR', '', 'M'));
    await c.load();
    expect(c.state.families.length, 2);
    expect(c.state.stats!.childCount, 2);
    await c.setUserType('SV');
    expect(c.state.userType, 'SV');
    expect(c.state.stats!.rows.map((r) => r.child.id), ['s1']);
    await c.selectFamily(c.state.families.last);
    expect(c.state.stats!.childCount, 0);
  });

  test('coupons within the month are included', () async {
    await fs.collection('pointsTransactions').add({
      'userId': 'c1',
      'userClass': 'X',
      'userGender': 'M',
      'type': 'MANUAL_ADDITION',
      'points': 5,
      'createdAt': Timestamp.fromDate(DateTime(2026, 11, 3)),
    });
    await fs.collection('pointsTransactions').add({
      'userId': 'c1',
      'userClass': 'X',
      'userGender': 'M',
      'type': 'MANUAL_ADDITION',
      'points': 9,
      'createdAt': Timestamp.fromDate(DateTime(2026, 10, 3)),
    });
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    expect(c.state.stats!.topCoupons.single.net, 5);
  });

  test('previous month bounded at the earliest available month', () async {
    await att('c1', DateTime(2026, 10, 4));
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    expect(c.state.canGoPrev, isTrue);
    await c.previousMonth();
    expect(c.state.month, 10);
    expect(c.state.canGoPrev, isFalse);
    await c.previousMonth();
    expect(c.state.month, 10);
  });

  test('needs-visit looks back into the previous month', () async {
    // now = Nov 3: window is Oct 14..Nov 3, read from Oct 12.
    final early = DateTime(2026, 11, 3, 12);
    await att('c1', DateTime(2026, 10, 25));
    await att('c2', DateTime(2026, 10, 13)); // before the window
    await att('c2', DateTime(2026, 10, 14), status: 'A');
    final c = StatisticsCubit(
        viewer: viewer('SV', 'X', 'M'), firestore: fs, now: () => early);
    await c.load();
    expect(c.state.stats!.needsVisit.map((u) => u.id), ['c2']);
    // A record exactly on the window start counts as present.
    await att('c2', DateTime(2026, 10, 14));
    await c.selectMonth(2026, 11);
    expect(c.state.stats!.needsVisit, isEmpty);
  });

  test('isAdmin servant sees all families', () async {
    final v = UserModel.fromMap({
      'fullName': 'V',
      'userType': 'SV',
      'userClass': 'X',
      'gender': 'M',
      'isAdmin': true,
    }, id: 'viewer');
    final c = cubit(v);
    await c.load();
    expect(c.state.families.length, 2);
    expect(c.state.error, isNull);
  });
}
