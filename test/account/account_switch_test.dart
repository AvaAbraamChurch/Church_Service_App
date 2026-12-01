import 'package:church/core/network/local/cache_helper.dart';
import 'package:church/core/services/account_manager_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemStore implements SecretStore {
  final m = <String, String>{};
  @override
  Future<String?> read(String key) async => m[key];
  @override
  Future<void> write(String key, String value) async => m[key] = value;
  @override
  Future<void> delete(String key) async => m.remove(key);
}

/// Fake Firebase: knows each email's real password.
class FakeAuth {
  final passwords = {'a@x.com': 'pa', 'b@x.com': 'pb'};
  String? current = 'a@x.com';
  final log = <String>[];

  Future<bool> verify(String email, String pw) async {
    log.add('verify $email');
    return passwords[email] == pw;
  }

  Future<void> signIn(String email, String pw) async {
    if (passwords[email] != pw) throw Exception('wrong');
    current = email;
    log.add('signIn $email');
  }

  Future<void> signOut() async {
    current = null;
    log.add('signOut');
  }
}

void main() {
  late MemStore store;
  late FakeAuth auth;
  late AccountManagerService svc;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CacheHelper.init();
    store = MemStore();
    auth = FakeAuth();
    svc = AccountManagerService(
      store: store,
      verify: auth.verify,
      signIn: auth.signIn,
      signOut: auth.signOut,
    );
  });

  Future<void> saveBoth() async {
    await svc.saveAccount(userId: 'A', email: 'a@x.com', password: 'pa',
        displayName: 'A', userType: 'SV');
    await svc.saveAccount(userId: 'B', email: 'b@x.com', password: 'pb',
        displayName: 'B', userType: 'CH');
  }

  test('each account keeps its own password', () async {
    await saveBoth();
    expect(store.m['account_pw_A'], 'pa');
    expect(store.m['account_pw_B'], 'pb');
  });

  test('switching back and forth works', () async {
    await saveBoth();
    expect(await svc.switchAccount('A'), SwitchResult.ok);
    expect(auth.current, 'a@x.com');
    expect(await svc.switchAccount('B'), SwitchResult.ok);
    expect(auth.current, 'b@x.com');
    expect(await svc.getActiveAccountId(), 'B');
  });

  test('a wrong password asks for it and does NOT sign the user out',
      () async {
    await saveBoth();
    auth.passwords['b@x.com'] = 'changed';
    expect(await svc.switchAccount('B'), SwitchResult.needsPassword);
    expect(auth.current, 'a@x.com');
    expect(auth.log, isNot(contains('signOut')));
  });

  test('a typed password switches and is remembered', () async {
    await saveBoth();
    auth.passwords['b@x.com'] = 'changed';
    expect(await svc.switchAccount('B', password: 'changed'), SwitchResult.ok);
    expect(auth.current, 'b@x.com');
    expect(store.m['account_pw_B'], 'changed');
  });

  test('old builds: the shared legacy slot is tried and migrated', () async {
    await saveBoth();
    store.m.remove('account_pw_A');
    store.m.remove('account_pw_B');
    store.m[r'account_pw_$userId'] = 'pb'; // last saved before the fix
    auth.current = 'a@x.com';
    expect(await svc.switchAccount('B'), SwitchResult.ok);
    expect(store.m['account_pw_B'], 'pb');
    // A's password was overwritten in the old shared slot → must be typed.
    expect(await svc.switchAccount('A'), SwitchResult.needsPassword);
    expect(auth.current, 'b@x.com');
  });

  test('a network error is a plain failure, not a password prompt', () async {
    await saveBoth();
    final s = AccountManagerService(
      store: store,
      verify: (_, _) async => throw Exception('offline'),
      signIn: auth.signIn,
      signOut: auth.signOut,
    );
    expect(await s.switchAccount('B'), SwitchResult.failed);
    expect(auth.current, 'a@x.com');
  });
}
