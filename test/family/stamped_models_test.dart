import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/attendance/visit_model.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/repositories/visit_repository.dart';
import 'package:church/core/utils/attendance_enum.dart';
import 'package:church/core/utils/family_stamp.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/core/utils/visit_enum.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

AttendanceModel _att({String? userClass, String? userGender, String userId = 'c1'}) =>
    AttendanceModel(
      id: 'a',
      userId: userId,
      userName: 'Kid',
      userType: UserType.child,
      date: DateTime(2026, 1, 2),
      status: AttendanceStatus.present,
      createdAt: DateTime(2026, 1, 2),
      userClass: userClass,
      userGender: userGender,
    );

VisitModel _visit({String? userClass, String? userGender}) => VisitModel(
      id: 'v',
      childId: 'c1',
      servantsId: const ['s1'],
      childName: 'Kid',
      servantsNames: const ['Serv'],
      userType: UserType.child,
      date: DateTime(2026, 1, 2, 10),
      visitType: VisitType.values.first,
      userClass: userClass,
      userGender: userGender,
    );

UserModel _user(String id, String cls, Gender g) => UserModel(
      id: id,
      shortId: id,
      fullName: 'Kid',
      username: id,
      email: '$id@x.com',
      userType: UserType.child,
      gender: g,
      userClass: cls,
      serviceType: ServiceType.values.first,
    );

void main() {
  group('attendance stamps', () {
    test('attendance toMap includes stamps', () {
      final m = _att(userClass: 'X', userGender: 'M').toMap();
      expect(m['userClass'], 'X');
      expect(m['userGender'], 'M');
    });

    test('attendance toMap omits null stamps', () {
      final m = _att().toMap();
      expect(m.containsKey('userClass'), isFalse);
      expect(m.containsKey('userGender'), isFalse);
    });

    test('pending attendance map round-trips stamps', () {
      final back = AttendanceModel.fromMap(
        _att(userClass: 'X', userGender: 'F').toMap(),
        id: 'a',
      );
      expect(back.userClass, 'X');
      expect(back.userGender, 'F');
      final viaJson = AttendanceModel.fromJson(
        _att(userClass: 'X', userGender: 'F').toJson(),
      );
      expect(viaJson.userClass, 'X');
      expect(viaJson.userGender, 'F');
    });
  });

  group('visit stamps', () {
    test('visit toMap includes stamps', () {
      final m = _visit(userClass: 'X', userGender: 'M').toMap();
      expect(m['userClass'], 'X');
      expect(m['userGender'], 'M');
      expect(_visit().toMap().containsKey('userClass'), isFalse);
    });

    test('visit round-trip keeps stamps', () {
      final back = VisitModel.fromMap(
        _visit(userClass: 'X', userGender: 'F').toMap(),
        id: 'v',
      );
      expect(back.userClass, 'X');
      expect(back.userGender, 'F');
    });

    test('merge branch merges into the existing visit of the same family',
        () async {
      final fs = FakeFirebaseFirestore();
      final repo = VisitRepository(firestore: fs);
      const scope = FamilyScope(userClass: 'X', userGender: 'M');
      final id = await repo.addVisit(_visit(userClass: 'X', userGender: 'M'));
      final merged = await repo.addOrMergeVisit(
        _visit(userClass: 'X', userGender: 'M').copyWith(servantsId: ['s2']),
        scope: scope,
      );
      expect(merged, id);
      final doc = (await fs.collection('visits').doc(id).get()).data()!;
      expect(doc['userClass'], 'X');
      expect(doc['servantsId'], containsAll(['s1', 's2']));
    });
  });

  group('stampAttendanceIfMissing', () {
    test('keeps an already stamped attendance untouched', () async {
      final a = _att(userClass: 'A', userGender: 'F');
      final out = await stampAttendanceIfMissing(
        a,
        cachedUsers: [_user('c1', 'B', Gender.male)],
        loadUserData: (_) async => fail('must not load'),
      );
      expect(out.userClass, 'A');
      expect(out.userGender, 'F');
    });

    test('fills from cached users first', () async {
      final out = await stampAttendanceIfMissing(
        _att(),
        cachedUsers: [_user('c1', ' B ', Gender.male)],
        loadUserData: (_) async => fail('must not load'),
      );
      expect(out.userClass, 'B');
      expect(out.userGender, 'M');
    });

    test('falls back to users/{id} document (legacy class key)', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('users').doc('c1').set({
        'class': 'Legacy',
        'gender': 'female',
      });
      final repo = UsersRepository(firestore: fs);
      final out = await stampAttendanceIfMissing(
        _att(),
        cachedUsers: const [],
        loadUserData: repo.getUserDataById,
      );
      expect(out.userClass, 'Legacy');
      expect(out.userGender, 'F');
    });

    test('fills only the missing field', () async {
      final out = await stampAttendanceIfMissing(
        _att(userClass: 'Keep'),
        cachedUsers: [_user('c1', 'B', Gender.female)],
        loadUserData: (_) async => null,
      );
      expect(out.userClass, 'Keep');
      expect(out.userGender, 'F');
    });

    test('unparseable gender stays empty like FamilyScope.stampFields', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('users').doc('c1').set({'userClass': 'Z'});
      final out = await stampAttendanceIfMissing(
        _att(),
        loadUserData: UsersRepository(firestore: fs).getUserDataById,
      );
      expect(out.userClass, 'Z');
      expect(out.userGender, '');
    });

    test('leaves unstamped when child cannot be found', () async {
      final fs = FakeFirebaseFirestore();
      final out = await stampAttendanceIfMissing(
        _att(),
        cachedUsers: null,
        loadUserData: UsersRepository(firestore: fs).getUserDataById,
      );
      expect(out.userClass, isNull);
      expect(out.userGender, isNull);
    });

    test('loader errors do not fail the write', () async {
      final out = await stampAttendanceIfMissing(
        _att(),
        loadUserData: (_) async => throw Exception('offline'),
      );
      expect(out.userClass, isNull);
    });
  });

  group('stampVisitIfMissing', () {
    test('fills from users doc', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('users').doc('c1').set({
        'userClass': 'Z',
        'gender': 'M',
      });
      final out = await stampVisitIfMissing(
        _visit(),
        loadUserData: UsersRepository(firestore: fs).getUserDataById,
      );
      expect(out.userClass, 'Z');
      expect(out.userGender, 'M');
    });
  });
}
