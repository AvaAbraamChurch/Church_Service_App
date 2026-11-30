import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/active_family.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Home/family_switcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserModel _sv(List<String> served) => UserModel(
  id: 'sv',
  shortId: 'sv',
  fullName: 'sv',
  username: 'sv',
  email: 'sv@x',
  userType: UserType.servant,
  gender: Gender.male,
  userClass: 'أولى',
  serviceType: ServiceType.primaryBoys,
  servedClasses: served,
);

Widget _host(UserModel u, void Function(String) onSwitched) => MaterialApp(
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: FamilySwitcherChip(user: u, onSwitched: onSwitched),
    ),
  ),
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ActiveFamily.init();
  });

  testWidgets('hidden for a servant with one class', (t) async {
    await t.pumpWidget(_host(_sv(const []), (_) {}));
    expect(find.byKey(const Key('family-switcher')), findsNothing);
  });

  testWidgets('picks another class, saves it and reports it', (t) async {
    String? switched;
    await t.pumpWidget(_host(_sv(['تانية']), (c) => switched = c));
    expect(find.text('أولى — بنين'), findsOneWidget);

    await t.tap(find.byKey(const Key('family-switcher')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('family-opt-تانية')));
    await t.pumpAndSettle();

    expect(switched, 'تانية');
    expect(ActiveFamily.selectedFor('sv'), 'تانية');
  });

  testWidgets('choosing the current class does nothing', (t) async {
    var calls = 0;
    await t.pumpWidget(_host(_sv(['تانية']), (_) => calls++));
    await t.tap(find.byKey(const Key('family-switcher')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('family-opt-أولى')));
    await t.pumpAndSettle();
    expect(calls, 0);
  });
}
