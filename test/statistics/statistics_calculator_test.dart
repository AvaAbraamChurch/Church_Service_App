import 'package:church/core/constants/strings.dart' as s;
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/attendance/visit_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:church/core/utils/attendance_enum.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/core/utils/visit_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel kid(String id, String name) => UserModel(
      id: id,
      shortId: id,
      fullName: name,
      username: id,
      email: '$id@x.com',
      userType: UserType.child,
      gender: Gender.male,
      userClass: 'X',
      serviceType: ServiceType.values.first,
    );

AttendanceModel att(String uid, DateTime d, String type,
        [AttendanceStatus st = AttendanceStatus.present]) =>
    AttendanceModel(
      id: '$uid-$d-$type',
      userId: uid,
      userName: uid,
      userType: UserType.child,
      date: d,
      status: st,
      attendanceType: type,
      createdAt: d,
    );

VisitModel visit(String uid, DateTime d) => VisitModel(
      id: '$uid-$d',
      childId: uid,
      servantsId: const [],
      childName: uid,
      servantsNames: const [],
      userType: UserType.child,
      date: d,
      visitType: VisitType.values.first,
    );

Map<String, dynamic> tx(String uid, String type, int pts, DateTime d) => {
      'userId': uid,
      'type': type,
      'points': pts,
      'createdAt': Timestamp.fromDate(d),
    };

MonthStats run({
  int year = 2026,
  int month = 11,
  DateTime? today,
  List<UserModel>? children,
  List<AttendanceModel> attendance = const [],
  List<VisitModel> visits = const [],
  List<Map<String, dynamic>> tx = const [],
}) =>
    StatisticsCalculator.compute(
      year: year,
      month: month,
      today: today ?? DateTime(2026, 11, 30),
      children: children ?? [kid('a', 'A'), kid('b', 'B')],
      attendance: attendance,
      visits: visits,
      pointsTransactions: tx,
    );

void main() {
  final a = kid('a', 'A');
  final b = kid('b', 'B');

  test('rate counts P and L only', () {
    final d = DateTime(2026, 11, 1, 10);
    final st = run(attendance: [
      att('a', d, s.holyMass),
      att('b', d, s.holyMass, AttendanceStatus.late),
      att('a', DateTime(2026, 11, 8, 10), s.holyMass),
      att('b', DateTime(2026, 11, 8, 10), s.holyMass, AttendanceStatus.absent),
    ]);
    // 3 present / (2 children * 2 service days)
    expect(st.attendanceRate, 0.75);
  });

  test('empty month yields dashes', () {
    final st = run();
    expect(st.attendanceRate, isNull);
    expect(st.mostAttendedType, isNull);
    expect(st.isEmpty, isTrue);
    expect(st.weeks.length, 5);
  });

  test('most attended type tie order', () {
    final d = DateTime(2026, 11, 1, 10);
    final st = run(attendance: [
      att('a', d, s.hymns),
      att('a', d, s.sunday),
    ]);
    expect(st.mostAttendedType, s.sunday);
  });

  test('lowest child tie by name', () {
    final d = DateTime(2026, 11, 1, 10);
    final st = run(
      children: [kid('z', 'Zed'), kid('y', 'Amr')],
      attendance: [att('z', d, s.sunday)],
    );
    expect(st.lowestChild!.fullName, 'Amr');
    final tie = run(children: [kid('z', 'Zed'), kid('y', 'Amr')]);
    expect(tie.lowestChild!.fullName, 'Amr');
    expect(run(children: []).lowestChild, isNull);
  });

  test('week buckets for february', () {
    final feb = run(year: 2026, month: 2, today: DateTime(2026, 3, 1), attendance: [
      att('a', DateTime(2026, 2, 28, 9), s.sunday),
      att('a', DateTime(2026, 2, 7, 9), s.sunday),
      att('a', DateTime(2026, 2, 8, 9), s.sunday),
    ]);
    expect(feb.weeks.length, 4);
    expect(feb.weeks.first.label, 'أسبوع 1');
    expect(feb.weeks[0].presentByType[s.sunday], 1);
    expect(feb.weeks[1].presentByType[s.sunday], 1);
    expect(feb.weeks[3].presentByType[s.sunday], 1);
    final mar = run(year: 2026, month: 3, today: DateTime(2026, 4, 1), attendance: [
      att('a', DateTime(2026, 3, 29, 9), s.sunday),
      att('a', DateTime(2026, 3, 31, 9), s.hymns),
    ]);
    expect(mar.weeks.length, 5);
    expect(mar.weeks[4].presentByType[s.sunday], 1);
    expect(mar.weeks[4].presentByType[s.hymns], 1);
  });

  test('needs visit window and service-day guard', () {
    final today = DateTime(2026, 11, 20);
    final st = run(today: today, attendance: [
      att('a', DateTime(2026, 11, 15, 9), s.sunday),
      att('b', DateTime(2026, 11, 15, 9), s.sunday, AttendanceStatus.absent),
      // outside the 21-day window (before Oct 31)
      att('b', DateTime(2026, 10, 20, 9), s.sunday),
    ]);
    expect(st.needsVisit.map((u) => u.id), ['b']);
    // no service day in window -> nobody flagged
    final none = run(today: DateTime(2026, 11, 20));
    expect(none.needsVisit, isEmpty);
  });

  test('needs visit for past month uses month end', () {
    final st = run(
      year: 2026,
      month: 9,
      today: DateTime(2026, 11, 16),
      attendance: [
        att('a', DateTime(2026, 9, 20, 9), s.sunday),
        att('b', DateTime(2026, 9, 5, 9), s.sunday), // before Sep 10 window start
        att('b', DateTime(2026, 8, 20, 9), s.sunday),
      ],
    );
    // window Sep 10..Sep 30
    expect(st.needsVisit.map((u) => u.id), ['b']);
  });

  test('top coupons net and top 5', () {
    final kids = [for (var i = 0; i < 7; i++) kid('k$i', 'N$i')];
    final d = DateTime(2026, 11, 5);
    final st = run(children: kids, tx: [
      tx('k0', 'MANUAL_ADDITION', 10, d),
      tx('k0', 'MANUAL_DEDUCTION', -4, d),
      for (var i = 1; i < 7; i++) tx('k$i', 'MANUAL_ADDITION', 5, d),
      tx('k6', 'MANUAL_DEDUCTION', -5, d), // net 0, excluded
      tx('k1', 'MANUAL_ADDITION', 100, DateTime(2026, 10, 5)), // other month
      tx('k2', 'OTHER', 100, d),
    ]);
    expect(st.topCoupons.length, 5);
    expect(st.topCoupons.first.child.id, 'k0');
    expect(st.topCoupons.first.net, 6);
    expect(st.topCoupons.map((c) => c.child.id), ['k0', 'k1', 'k2', 'k3', 'k4']);
    expect(st.topCoupons.any((c) => c.child.id == 'k6'), isFalse);
  });

  test('records of non-listed users are ignored', () {
    final d = DateTime(2026, 11, 1, 10);
    final st = run(
      children: [a],
      attendance: [att('a', d, s.sunday), att('ghost', d, s.hymns)],
      visits: [visit('ghost', d)],
      tx: [tx('ghost', 'MANUAL_ADDITION', 9, d)],
    );
    expect(st.attendanceRate, 1.0);
    expect(st.rows.length, 1);
    expect(st.topCoupons, isEmpty);
  });

  test('rows include visits', () {
    final st = run(children: [a, b], visits: [
      visit('a', DateTime(2026, 11, 2)),
      visit('a', DateTime(2026, 11, 9)),
      visit('a', DateTime(2026, 10, 9)),
    ], attendance: [
      att('b', DateTime(2026, 11, 1, 9), s.bibleClass),
    ]);
    expect(st.rows.firstWhere((r) => r.child.id == 'a').visits, 2);
    expect(st.rows.firstWhere((r) => r.child.id == 'b').presentByType[s.bibleClass], 1);
    expect(st.isEmpty, isFalse);
  });

  test('duplicate records count once', () {
    final d = DateTime(2026, 11, 1, 10);
    final st = run(attendance: [
      att('a', d, s.holyMass),
      att('a', d.add(const Duration(minutes: 5)), s.holyMass),
      att('b', d, s.holyMass, AttendanceStatus.absent),
      att('b', d, s.holyMass),
    ]);
    // a and b each present once on 1 service day.
    expect(st.attendanceRate, 1.0);
    expect(st.rows.first.presentByType[s.holyMass], 1);
    expect(st.weeks.first.presentByType[s.holyMass], 2);
  });

  test('needs-visit window starts exactly 20 calendar days before its end', () {
    // today Nov 21 -> window Nov 1..Nov 21 (calendar days, DST-safe).
    final today = DateTime(2026, 11, 21, 18);
    final onStart = run(today: today, attendance: [
      att('a', DateTime(2026, 11, 1), s.holyMass),
      att('b', DateTime(2026, 10, 31, 23), s.holyMass),
    ]);
    // b's record is before the window; a's is exactly on windowStart.
    expect(onStart.needsVisit.map((c) => c.id), ['b']);
  });

  test('window start ignores DST (Oct 28 counts for Nov 17)', () {
    final st = run(today: DateTime(2026, 11, 17, 9), attendance: [
      att('a', DateTime(2026, 10, 28), s.holyMass),
    ]);
    expect(st.needsVisit.map((c) => c.id), ['b']);
  });
}
