import 'package:church/core/models/notification_prefs.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/nogm_notifier.dart';
import 'package:church/modules/Settings/settings_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _u = UserModel.fromMap({
  'fullName': 'مارك',
  'userType': 'CH',
  'userClass': 'X',
  'gender': 'M',
}, id: 'c1');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('password validation', () {
    expect(validateNewPassword('123', '123'), isNotNull);
    expect(validateNewPassword('123456', '123457'), isNotNull);
    expect(validateNewPassword('123456', '123456'), isNull);
  });

  test('prefs default on; missing map = on', () {
    expect(NotificationPrefs.fromUserData(null).coupons, isTrue);
    final p = NotificationPrefs.fromUserData({
      'notificationPrefs': {'nogm': false},
    });
    expect(p.coupons, isTrue);
    expect(p.nogm, isFalse);
  });

  test('senders skip users who turned a type off', () async {
    final fs = FakeFirebaseFirestore();
    await fs.collection('users').doc('a').set({
      'userType': 'CH',
      'notificationPrefs': {'coupons': false, 'nogm': false},
    });
    await fs.collection('users').doc('b').set({'userType': 'CH'});
    final sent = <String>[];
    Future<void> rec({
      required String userId,
      required String title,
      required String body,
      required Map<String, String> data,
      required String type,
      List<String>? fcmTokens,
    }) async => sent.add('$type:$userId');
    await CouponNotifier(
      firestore: fs,
      sender: rec,
    ).notify(userId: 'a', delta: 5, reason: 'r', newBalance: 5);
    await CouponNotifier(
      firestore: fs,
      sender: rec,
    ).notify(userId: 'b', delta: 5, reason: 'r', newBalance: 5);
    final n = await NogmNotifier(
      firestore: fs,
      sender: rec,
    ).notifyChildren(title: 't', body: 'b');
    expect(n, 1);
    expect(sent, ['coupon_update:b', 'nogm:b']);
  });

  testWidgets('switches save, font persists, logout asks first', (t) async {
    NotificationPrefs? saved;
    var loggedOut = false;
    await t.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          user: _u,
          loadUserDoc: (_) async => {
            'notificationPrefs': {'coupons': true, 'nogm': true},
          },
          savePrefs: (_, p) async => saved = p,
          onLogout: (_) async => loggedOut = true,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('settings-notif-nogm')));
    await t.pumpAndSettle();
    expect(saved?.nogm, isFalse);
    expect(saved?.coupons, isTrue);

    await t.drag(
      find.byKey(const Key('settings-bible-font')),
      const Offset(-200, 0),
    );
    await t.pumpAndSettle();
    expect(await BiblePrefs.fontSize(), isNot(BiblePrefs.defaultFontSize));

    await t.scrollUntilVisible(
      find.byKey(const Key('settings-logout')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('settings-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.ensureVisible(find.byKey(const Key('settings-logout')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('settings-logout')));
    await t.pumpAndSettle();
    expect(loggedOut, isFalse);
    await t.tap(find.byKey(const Key('settings-logout-confirm')));
    await t.pumpAndSettle();
    expect(loggedOut, isTrue);
  });
}
