import 'package:church/core/models/family_option.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/active_family.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserModel _u({
  String id = 'sv',
  UserType type = UserType.servant,
  String cls = 'أولى',
  List<String> served = const [],
  bool admin = false,
}) => UserModel(
  id: id,
  shortId: id,
  fullName: id,
  username: id,
  email: '$id@x',
  userType: type,
  gender: Gender.male,
  userClass: cls,
  serviceType: ServiceType.primaryBoys,
  isAdmin: admin,
  servedClasses: served,
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ActiveFamily.init();
  });

  test('a servant serves his own class plus the assigned ones', () {
    expect(ActiveFamily.classesOf(_u(served: ['تانية', 'أولى', ' '])), [
      'أولى',
      'تانية',
    ]);
    expect(ActiveFamily.classesOf(_u()), ['أولى']);
    expect(
      ActiveFamily.classesOf(_u(type: UserType.child, served: ['تانية'])),
      ['أولى'],
    );
  });

  test('switching changes the class the signed-in servant works on', () async {
    final sv = _u(served: ['تانية']);
    expect(ActiveFamily.apply(sv, signedInUid: 'sv').userClass, 'أولى');

    await ActiveFamily.select('sv', 'تانية');
    final active = ActiveFamily.apply(sv, signedInUid: 'sv');
    expect(active.userClass, 'تانية');
    expect(active.homeClass, 'أولى');
    expect(FamilyScope.restrictionFor(active)!.userClass, 'تانية');
    // Another user loaded on the same device keeps his real class.
    expect(
      ActiveFamily.apply(
        _u(id: 'other', served: ['تانية']),
        signedInUid: 'sv',
      ).userClass,
      'أولى',
    );
  });

  test(
    'a class that is no longer assigned falls back to the home class',
    () async {
      await ActiveFamily.select('sv', 'تالتة');
      expect(
        ActiveFamily.apply(_u(served: ['تانية']), signedInUid: 'sv').userClass,
        'أولى',
      );
    },
  );

  test('the choice survives a restart', () async {
    await ActiveFamily.select('sv', 'تانية');
    await ActiveFamily.init();
    expect(
      ActiveFamily.apply(_u(served: ['تانية']), signedInUid: 'sv').userClass,
      'تانية',
    );
  });

  test('family pickers list every served class in his gender', () {
    final opts = familyOptionsFor(
      ActiveFamily.apply(_u(served: ['تانية']), signedInUid: 'sv'),
      const [],
    );
    expect(opts.map((o) => o.label), ['أولى — بنين', 'تانية — بنين']);
  });
}
