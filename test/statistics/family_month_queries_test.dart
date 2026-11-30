import 'package:church/core/models/family_scope.dart';
import 'package:church/core/repositories/attendance_repository.dart';
import 'package:church/core/repositories/visit_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const _x = FamilyScope(userClass: 'X', userGender: 'M');

Map<String, dynamic> _att(DateTime d, String cls, String g) => {
      'userId': 'u',
      'userName': 'U',
      'userType': 'child',
      'date': d.toIso8601String(),
      'status': 'P',
      'attendanceType': 'القداس',
      'createdAt': d.toIso8601String(),
      'userClass': cls,
      'userGender': g,
    };

void main() {
  late FakeFirebaseFirestore fs;
  setUp(() => fs = FakeFirebaseFirestore());

  test('getFamilyAttendance bounds and family filter', () async {
    final c = fs.collection('attendance');
    await c.add(_att(DateTime(2026, 10, 31, 23), 'X', 'M')); // before
    await c.add(_att(DateTime(2026, 11, 1), 'X', 'M')); // in (lower bound)
    await c.add(_att(DateTime(2026, 11, 20, 10), 'X', 'M')); // in
    await c.add(_att(DateTime(2026, 11, 20, 10), 'Y', 'M')); // other class
    await c.add(_att(DateTime(2026, 11, 20, 10), 'X', 'F')); // other gender
    await c.add(_att(DateTime(2026, 12, 1), 'X', 'M')); // upper bound excl.
    final r = await AttendanceRepository(firestore: fs)
        .getFamilyAttendance(_x, DateTime(2026, 11, 1), DateTime(2026, 12, 1));
    expect(r.length, 2);
  });

  test('getFamilyVisits bounds and family filter', () async {
    Map<String, dynamic> v(DateTime d, String cls) => {
          'childId': 'u',
          'servantsId': [],
          'servantsNames': [],
          'childName': 'U',
          'userType': 'C',
          'visitType': 'home',
          'date': Timestamp.fromDate(d),
          'userClass': cls,
          'userGender': 'M',
        };
    final c = fs.collection('visits');
    await c.add(v(DateTime(2026, 10, 31), 'X'));
    await c.add(v(DateTime(2026, 11, 1), 'X'));
    await c.add(v(DateTime(2026, 11, 10), 'Y'));
    await c.add(v(DateTime(2026, 12, 1), 'X'));
    final r = await VisitRepository(firestore: fs)
        .getFamilyVisits(_x, DateTime(2026, 11, 1), DateTime(2026, 12, 1));
    expect(r.length, 1);
  });

  test('earliestFamilyAttendance', () async {
    final repo = AttendanceRepository(firestore: fs);
    expect(await repo.earliestFamilyAttendance(_x), isNull);
    final c = fs.collection('attendance');
    await c.add(_att(DateTime(2026, 5, 3), 'Y', 'M')); // other family, earlier
    await c.add(_att(DateTime(2026, 8, 9), 'X', 'M'));
    await c.add(_att(DateTime(2026, 7, 5), 'X', 'M'));
    expect(await repo.earliestFamilyAttendance(_x), DateTime(2026, 7, 5));
  });
}
