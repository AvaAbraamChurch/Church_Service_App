import 'package:church/core/network/local/cache_helper.dart';
import 'package:church/core/services/account_manager_service.dart';
import 'package:church/modules/AccountSwitcher/account_switcher_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeManager extends AccountManagerService {
  final calls = <String?>[];
  FakeManager() : super(store: _NoStore(), verify: (_, _) async => false,
      signIn: (_, _) async {}, signOut: () async {});

  @override
  Future<List<Map<String, dynamic>>> getSavedAccounts() async => [
        {'userId': 'A', 'email': 'a@x.com', 'displayName': 'أندرو', 'userType': 'SV'},
        {'userId': 'B', 'email': 'b@x.com', 'displayName': 'مينا', 'userType': 'CH'},
      ];
  @override
  Future<String?> getActiveAccountId() async => 'A';
  @override
  Future<SwitchResult> switchAccount(String userId, {String? password}) async {
    calls.add(password);
    return password == 'right' ? SwitchResult.ok : SwitchResult.needsPassword;
  }
}

class _NoStore implements SecretStore {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}

void main() {
  testWidgets('asks for the password, says when it is wrong, then switches',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    await CacheHelper.init();
    final m = FakeManager();
    t.view.physicalSize = const Size(900, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: AccountSwitcherScreen(accountManager: m)));
    await t.pumpAndSettle();

    await t.tap(find.text('مينا'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('switch-password')), findsOneWidget);

    await t.enterText(find.byKey(const Key('switch-password')), 'wrong');
    await t.tap(find.byKey(const Key('switch-password-ok')));
    await t.pumpAndSettle();
    expect(find.text('كلمة المرور غلط، جرّب تاني'), findsOneWidget);

    await t.enterText(find.byKey(const Key('switch-password')), 'right');
    await t.tap(find.byKey(const Key('switch-password-ok')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(m.calls, [null, 'wrong', 'right']);
    expect(find.text('تم التبديل إلى الحساب بنجاح'), findsOneWidget);
    // Let the short pause before the restart finish; replace the screen so
    // the splash (which needs Firebase) isn't built here.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
