import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/family_query.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _user({
  UserType type = UserType.servant,
  String userClass = 'X',
  Gender gender = Gender.male,
  bool isAdmin = false,
}) {
  return UserModel(
    id: 'u1',
    shortId: 's1',
    fullName: 'Test User',
    username: 'test',
    email: 'test@example.com',
    userType: type,
    gender: gender,
    userClass: userClass,
    serviceType: ServiceType.values.first,
    isAdmin: isAdmin,
  );
}

void main() {
  group('FamilyScope', () {
    test('ofUser trims class and uses gender code', () {
      final scope = FamilyScope.ofUser(
        _user(userClass: ' أسرة مارمرقس ', gender: Gender.male),
      );
      expect(
        scope,
        const FamilyScope(userClass: 'أسرة مارمرقس', userGender: 'M'),
      );
    });

    test('fromUserData falls back to legacy class key', () {
      final scope = FamilyScope.fromUserData({'class': 'X', 'gender': 'F'});
      expect(scope, const FamilyScope(userClass: 'X', userGender: 'F'));
    });

    test('ofUser female', () {
      expect(FamilyScope.ofUser(_user(gender: Gender.female)),
          const FamilyScope(userClass: 'X', userGender: 'F'));
    });

    test('ofUser on a model read from a map canonicalises the raw gender', () {
      String g(Map<String, dynamic> extra) => FamilyScope.ofUser(
            UserModel.fromMap({'userClass': 'X', ...extra}, id: 'u1'),
          ).userGender;
      expect(g({}), '');
      expect(g({'gender': 'xyz'}), '');
      expect(g({'gender': 'أنثى'}), 'F');
      expect(g({'gender': 'male'}), 'M');
      // Agrees with fromUserData.
      expect(g({'gender': 'xyz'}),
          FamilyScope.fromUserData({'userClass': 'X', 'gender': 'xyz'}).userGender);
    });

    test('copyWith(gender) supersedes the raw value', () {
      final m = UserModel.fromMap({'userClass': 'X'}, id: 'u1')
          .copyWith(gender: Gender.female);
      expect(FamilyScope.ofUser(m).userGender, 'F');
    });

    test('fromUserData normalizes legacy gender words', () {
      expect(FamilyScope.fromUserData({'userClass': 'X', 'gender': 'male'}),
          const FamilyScope(userClass: 'X', userGender: 'M'));
      expect(FamilyScope.fromUserData({'userClass': 'X', 'gender': 'female'}),
          const FamilyScope(userClass: 'X', userGender: 'F'));
      expect(FamilyScope.fromUserData({'userClass': 'X', 'gender': 'أنثى'}),
          const FamilyScope(userClass: 'X', userGender: 'F'));
      expect(FamilyScope.fromUserData({'userClass': 'X', 'gender': ' m '}),
          const FamilyScope(userClass: 'X', userGender: 'M'));
    });

    test('fromUserData unparseable gender is incomplete', () {
      final scope =
          FamilyScope.fromUserData({'userClass': 'X', 'gender': 'xyz'});
      expect(scope.userGender, '');
      expect(scope.isComplete, false);
    });

    test('fromUserData prefers userClass over class', () {
      final scope = FamilyScope.fromUserData(
          {'userClass': 'A', 'class': 'B', 'gender': 'M'});
      expect(scope.userClass, 'A');
    });

    test('fromUserData missing keys is incomplete', () {
      final scope = FamilyScope.fromUserData({});
      expect(scope, const FamilyScope(userClass: '', userGender: ''));
      expect(scope.isComplete, false);
    });

    test('restrictionFor returns scope only for servants', () {
      expect(
          FamilyScope.restrictionFor(
              _user(type: UserType.servant, userClass: ' X ')),
          const FamilyScope(userClass: 'X', userGender: 'M'));
      expect(FamilyScope.restrictionFor(_user(type: UserType.priest)), isNull);
      expect(
          FamilyScope.restrictionFor(_user(type: UserType.superServant)),
          isNull);
      expect(FamilyScope.restrictionFor(_user(type: UserType.child)), isNull);
      expect(
          FamilyScope.restrictionFor(
              _user(type: UserType.servant, isAdmin: true)),
          isNull);
    });

    test('isComplete false when class empty', () {
      expect(const FamilyScope(userClass: '', userGender: 'M').isComplete,
          false);
      expect(const FamilyScope(userClass: 'X', userGender: 'M').isComplete,
          true);
    });

    test('stampFields keys', () {
      expect(const FamilyScope(userClass: 'X', userGender: 'M').stampFields,
          {'userClass': 'X', 'userGender': 'M'});
    });
  });

  group('inFamily', () {
    late FakeFirebaseFirestore db;

    setUp(() async {
      db = FakeFirebaseFirestore();
      final col = db.collection('attendance');
      await col.add({'userClass': 'X', 'userGender': 'M', 'n': 1});
      await col.add({'userClass': 'X', 'userGender': 'F', 'n': 2});
      await col.add({'userClass': 'Y', 'userGender': 'M', 'n': 3});
    });

    test('filters by both fields', () async {
      final snap = await db
          .collection('attendance')
          .inFamily(const FamilyScope(userClass: 'X', userGender: 'M'))
          .get();
      expect(snap.docs.length, 1);
      expect(snap.docs.single.data()['n'], 1);
    });

    test('inFamily(null) leaves query unchanged', () async {
      final snap = await db.collection('attendance').inFamily(null).get();
      expect(snap.docs.length, 3);
    });

    test('honors custom field names', () async {
      final col = db.collection('nested');
      await col.add({
        'metadata': {'userClass': 'X', 'userGender': 'M'},
        'n': 1,
      });
      await col.add({
        'metadata': {'userClass': 'X', 'userGender': 'F'},
        'n': 2,
      });
      final snap = await col
          .inFamily(const FamilyScope(userClass: 'X', userGender: 'M'),
              classField: 'metadata.userClass',
              genderField: 'metadata.userGender')
          .get();
      expect(snap.docs.length, 1);
      expect(snap.docs.single.data()['n'], 1);
    });
  });
}
