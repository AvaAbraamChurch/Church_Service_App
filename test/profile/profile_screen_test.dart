import 'dart:async';

import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Profile/profile_badges.dart';
import 'package:church/modules/Profile/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _u(UserType t) => UserModel(
  id: 'u1',
  shortId: 'u1',
  fullName: 'كيرلس فادي',
  username: 'kero',
  email: 'kero@x.com',
  phoneNumber: '0100',
  userType: t,
  gender: Gender.male,
  userClass: 'أسرة مارجرجس',
  serviceType: ServiceType.primaryBoys,
  couponPoints: 1250,
  birthday: DateTime(2013, 1, 15),
);

void main() {
  late StreamController<UserModel?> users;
  late List<Map<String, dynamic>> saved;

  setUp(() {
    users = StreamController<UserModel?>();
    saved = [];
  });
  tearDown(() {
    users.close(); // not awaited: never completes when nobody listened
  });

  Future<void> pump(WidgetTester t, UserModel u) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ProfileScreen(
            userStream: users.stream,
            saveUser: (uid, data) async => saved.add({'uid': uid, ...data}),
            loadStats: (_) async => const ProfileStats(
              streakDays: 8,
              chaptersRead: 3,
              coupons: 1250,
            ),
          ),
        ),
      ),
    );
    users.add(u);
    await t.pumpAndSettle();
  }

  testWidgets('child sees identity, coupons and badges', (t) async {
    await pump(t, _u(UserType.child));
    expect(find.byKey(const Key('profile-name')), findsOneWidget);
    expect(find.textContaining('1250', findRichText: true), findsOneWidget);
    expect(find.text('2 / 5'), findsOneWidget); // مواظب + جامع الكوبونات
    expect(find.text('بيانات المخدوم'), findsOneWidget);
    expect(find.textContaining('15/1/2013'), findsOneWidget);
  });

  testWidgets('staff has no badges row', (t) async {
    await pump(t, _u(UserType.servant));
    expect(find.byKey(const Key('profile-badges-count')), findsNothing);
    expect(find.text('بياناتي'), findsOneWidget);
  });

  testWidgets('edit → save sends editable fields only (never email)', (
    t,
  ) async {
    await pump(t, _u(UserType.child));
    await t.tap(find.byKey(const Key('profile-edit')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('profile-field-phone')), '0122');
    final save = find.byKey(const Key('profile-save'));
    await t.scrollUntilVisible(
      save,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('profile-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.tap(save);
    await t.pumpAndSettle();
    expect(saved.single['phoneNumber'], '0122');
    expect(saved.single['fullName'], 'كيرلس فادي');
    expect(saved.single.containsKey('email'), isFalse);
    expect(find.byKey(const Key('profile-save')), findsNothing);
  });

  testWidgets('name cannot be emptied', (t) async {
    await pump(t, _u(UserType.child));
    await t.tap(find.byKey(const Key('profile-edit')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('profile-field-name')), '  ');
    final save = find.byKey(const Key('profile-save'));
    await t.scrollUntilVisible(
      save,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('profile-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.tap(save);
    await t.pumpAndSettle();
    expect(saved, isEmpty);
  });

  test('age', () {
    expect(ageOn(DateTime(2013, 1, 15), DateTime(2026, 1, 14)), 12);
    expect(ageOn(DateTime(2013, 1, 15), DateTime(2026, 1, 15)), 13);
  });
}
