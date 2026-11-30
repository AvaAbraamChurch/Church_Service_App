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

  test('absence pref defaults on; missing map = on', () {
    expect(NotificationPrefs.fromUserData(null).absence, isTrue);
    expect(
        NotificationPrefs.fromUserData({'notificationPrefs': {'nogm': false}})
            .absence,
        isTrue);
  });

  test('absence false is read and written back', () {
    final p = NotificationPrefs.fromUserData({
      'notificationPrefs': {'absence': false},
    });
    expect(p.absence, isFalse);
    expect(p.coupons, isTrue);
    expect(p.toMap()['absence'], isFalse);
    expect(p.copyWith(absence: true).absence, isTrue);
    expect(p.copyWith(nogm: false).absence, isFalse);
  });

  testWidgets('servant sees the absence switch and it saves', (t) async {
    NotificationPrefs? saved;
    await _open(t, _user('SV'), onSave: (p) => saved = p);
    final sw = find.byKey(const Key('settings-notif-absence'));
    expect(sw, findsOneWidget);
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(saved?.absence, isFalse);
    expect(saved?.nogm, isTrue);
  });

  testWidgets('child does not see the absence switch', (t) async {
    await _open(t, _user('CH'));
    expect(find.byKey(const Key('settings-notif-absence')), findsNothing);
  });
}
