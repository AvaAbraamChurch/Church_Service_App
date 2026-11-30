import 'package:church/core/constants/strings.dart' as s;
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/statistics/absence_calculator.dart';
import 'package:church/core/utils/attendance_enum.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

// Mirrors supabase/functions/absence-alerts/absence_test.ts.

final today = DateTime(2026, 11, 28, 15);

UserModel kid(String id, {bool active = true, DateTime? createdAt}) => UserModel(
      id: id,
      shortId: id,
      fullName: id,
      username: id,
      email: '$id@x.com',
      userType: UserType.child,
      gender: Gender.male,
      userClass: 'X',
      serviceType: ServiceType.values.first,
      isActive: active,
      createdAt: createdAt,
    );

AttendanceModel att(String uid, DateTime d,
        {String type = s.sunday, AttendanceStatus st = AttendanceStatus.present}) =>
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

/// A child present yesterday, so the family is never skipped.
final anchorKid = kid('anchor');
final anchorAtt = att('anchor', DateTime(2026, 11, 27, 10));

ChildAbsence? only(List<UserModel> kids, List<AttendanceModel> recs, String id) {
  final res = absencesFor([anchorKid, ...kids], [anchorAtt, ...recs], today);
  for (final c in res) {
    if (c.child.id == id) return c;
  }
  return null;
}

void main() {
  test('kid absent 14 days is two', () {
    final c = only([kid('k')], [att('k', DateTime(2026, 11, 14, 10))], 'k');
    expect(c?.level, AbsenceLevel.two);
    expect(c?.lastAttended, DateTime(2026, 11, 14));
    expect(c?.weeks, 2);
  });

  test('kid absent 21 days is three (late counts as attended)', () {
    final c = only([kid('k')],
        [att('k', DateTime(2026, 11, 7, 9), st: AttendanceStatus.late)], 'k');
    expect(c?.level, AbsenceLevel.three);
    expect(c?.weeks, 3);
  });

  test('13 days is not listed', () {
    expect(only([kid('k')], [att('k', DateTime(2026, 11, 15, 23, 30))], 'k'),
        isNull);
  });

  test('late-evening record uses its calendar date', () {
    final c = only([kid('k')], [att('k', DateTime(2026, 11, 14, 23, 59))], 'k');
    expect(c?.level, AbsenceLevel.two);
  });

  test('no records → three with null lastAttended', () {
    final c = only([kid('k')], [], 'k');
    expect(c?.level, AbsenceLevel.three);
    expect(c?.lastAttended, isNull);
  });

  test('visits and absent/excused records do not count', () {
    final c = only([
      kid('k')
    ], [
      att('k', DateTime(2026, 11, 27, 10), type: s.visit),
      att('k', DateTime(2026, 11, 27, 11), type: s.homeVisit),
      att('k', DateTime(2026, 11, 26, 10), st: AttendanceStatus.absent),
      att('k', DateTime(2026, 11, 25, 10), st: AttendanceStatus.excused),
    ], 'k');
    expect(c?.level, AbsenceLevel.three);
  });

  test('family with no records in the last 14 days → empty', () {
    expect(
        absencesFor([kid('a'), kid('b')], [att('a', DateTime(2026, 11, 10))],
            today),
        isEmpty);
  });

  test('a visit alone does not keep a family from being skipped', () {
    expect(
        absencesFor(
            [kid('a')], [att('a', DateTime(2026, 11, 27), type: s.visit)], today),
        isEmpty);
  });

  test('inactive and new kids are ignored', () {
    expect(only([kid('off', active: false)], [], 'off'), isNull);
    expect(only([kid('new', createdAt: DateTime(2026, 11, 20))], [], 'new'),
        isNull);
  });

  test('three first, then two, each by name', () {
    final res = absencesFor([
      anchorKid,
      kid('ب'),
      kid('أ'),
      kid('ج'),
    ], [
      anchorAtt,
      att('ب', DateTime(2026, 11, 12)),
      att('أ', DateTime(2026, 11, 13)),
    ], today);
    expect(res.map((c) => c.child.id), ['ج', 'أ', 'ب']);
  });

  test('createdAt read from Firestore (Timestamp or string) hides new kids', () {
    UserModel fromDoc(String id, Object createdAt) => UserModel.fromMap({
          'fullName': id,
          'userType': 'CH',
          'userClass': 'X',
          'gender': 'M',
          'createdAt': createdAt,
        }, id: id);
    final ts = fromDoc('ts', Timestamp.fromDate(DateTime(2026, 11, 24)));
    final str = fromDoc('str', '2026-11-20T10:00:00.000');
    final old = fromDoc('old', Timestamp.fromDate(DateTime(2026, 1, 1)));
    expect(ts.createdAt, DateTime(2026, 11, 24));
    final ids = absencesFor([anchorKid, ts, str, old], [anchorAtt], today)
        .map((c) => c.child.id);
    expect(ids, ['old']);
  });
}
