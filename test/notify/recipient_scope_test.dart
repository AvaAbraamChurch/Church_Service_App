import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Notifications/recipient_scope.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel sender(UserType t, {bool admin = false}) => UserModel(
      id: 'me',
      shortId: 'me',
      fullName: 'me',
      username: 'me',
      email: 'me@x.com',
      userType: t,
      gender: Gender.male,
      userClass: 'X',
      serviceType: ServiceType.values.first,
      isAdmin: admin,
    );

void main() {
  test('admin servant can reach everyone in the church', () {
    final s = recipientScopeFor(sender(UserType.servant, admin: true));
    expect(s.wholeChurch, isTrue);
    expect(s.groups, [
      UserType.priest,
      UserType.superServant,
      UserType.servant,
      UserType.child,
    ]);
  });

  test('admin super-servant can reach everyone too', () {
    final s = recipientScopeFor(sender(UserType.superServant, admin: true));
    expect(s.wholeChurch, isTrue);
    expect(s.groups.length, 4);
  });

  test('priest reaches the whole church below him', () {
    final s = recipientScopeFor(sender(UserType.priest));
    expect(s.wholeChurch, isTrue);
    expect(s.groups,
        [UserType.superServant, UserType.servant, UserType.child]);
  });

  test('plain servant only reaches his class children', () {
    final s = recipientScopeFor(sender(UserType.servant));
    expect(s.wholeChurch, isFalse);
    expect(s.groups, [UserType.child]);
  });

  test('plain super-servant reaches servants and children', () {
    final s = recipientScopeFor(sender(UserType.superServant));
    expect(s.wholeChurch, isFalse);
    expect(s.groups, [UserType.servant, UserType.child]);
  });
}
