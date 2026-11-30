import 'package:church/core/models/notification_prefs.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/modules/Settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserModel _user(String type) => UserModel.fromMap({
      'fullName': 'خادم',
      'userType': type,
      'userClass': 'X',
      'gender': 'M',
    }, id: 'u1');

Future<void> _open(WidgetTester t, UserModel u,
    {void Function(NotificationPrefs)? onSave}) async {
  t.view.physicalSize = const Size(900, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: SettingsScreen(
      user: u,
      loadUserDoc: (_) async => {
        'notificationPrefs': {'coupons': true, 'nogm': true},
      },
      savePrefs: (_, p) async => onSave?.call(p),
      onLogout: (_) async {},
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('monthly regulars pref defaults on and round-trips', () {
    expect(NotificationPrefs.fromUserData(null).regulars, isTrue);
    final p = NotificationPrefs.fromUserData({
      'notificationPrefs': {'regulars': false},
    });
    expect(p.regulars, isFalse);
    expect(p.absence, isTrue);
    expect(p.toMap()['regulars'], isFalse);
    expect(p.copyWith(regulars: true).regulars, isTrue);
    expect(p.copyWith(absence: false).regulars, isFalse);
  });

  testWidgets('servant sees the monthly report switch and it saves', (t) async {
    NotificationPrefs? saved;
    await _open(t, _user('SV'), onSave: (p) => saved = p);
    final sw = find.byKey(const Key('settings-notif-regulars'));
    expect(sw, findsOneWidget);
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(saved?.regulars, isFalse);
    expect(saved?.absence, isTrue);
  });

  testWidgets('child does not see the monthly report switch', (t) async {
    await _open(t, _user('CH'));
    expect(find.byKey(const Key('settings-notif-regulars')), findsNothing);
  });
}
