import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../network/local/cache_helper.dart';

/// Where account passwords are kept (encrypted OS storage in the app).
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _SecureStore implements SecretStore {
  /// OS-backed encrypted storage (Keychain on iOS, EncryptedSharedPreferences
  /// on Android). Plain SharedPreferences is NOT encrypted, so credentials
  /// must never be written there.
  static const FlutterSecureStorage _s = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

enum SwitchResult {
  ok,

  /// No stored password works for that account (never saved, saved by an
  /// old build, or changed since): ask the user and call again with it.
  needsPassword,

  /// Could not check (e.g. offline) — nothing changed.
  failed,
}

typedef CredentialCheck = Future<bool> Function(String email, String password);
typedef SignIn = Future<void> Function(String email, String password);

const _wrongCredentialCodes = {
  'wrong-password',
  'invalid-credential',
  'invalid-login-credentials',
  'user-not-found',
  'user-disabled',
  'invalid-email',
};

/// Tries [password] on a separate Firebase app instance, so the signed-in
/// user is untouched when it's wrong.
Future<bool> _firebaseVerify(String email, String password) async {
  const name = 'account-switch-check';
  final app = Firebase.apps.any((a) => a.name == name)
      ? Firebase.app(name)
      : await Firebase.initializeApp(name: name, options: Firebase.app().options);
  final auth = FirebaseAuth.instanceFor(app: app);
  try {
    await auth.signInWithEmailAndPassword(email: email, password: password);
    await auth.signOut();
    return true;
  } on FirebaseAuthException catch (e) {
    if (_wrongCredentialCodes.contains(e.code)) return false;
    rethrow;
  }
}

/// Service to manage multiple user accounts and switching between them
class AccountManagerService {
  static const String _accountsKey = 'saved_accounts';
  static const String _activeAccountKey = 'active_account_id';

  /// Builds before Dec 2026 wrote every account's password under this one
  /// literal key (an escaped `$`), each login overwriting the last.
  static const String _legacySharedKey = r'account_pw_$userId';

  final SecretStore _store;
  final CredentialCheck _verify;
  final SignIn _signIn;
  final Future<void> Function() _signOut;

  AccountManagerService({
    SecretStore? store,
    CredentialCheck? verify,
    SignIn? signIn,
    Future<void> Function()? signOut,
  }) : _store = store ?? _SecureStore(),
       _verify = verify ?? _firebaseVerify,
       _signIn = signIn ??
           ((e, p) => FirebaseAuth.instance
               .signInWithEmailAndPassword(email: e, password: p)),
       _signOut = signOut ?? (() => FirebaseAuth.instance.signOut());

  static String _passwordKey(String userId) => 'account_pw_$userId';

  /// Get all saved accounts
  Future<List<Map<String, dynamic>>> getSavedAccounts() async {
    try {
      final accountsJson = await CacheHelper.getData(key: _accountsKey);

      if (accountsJson == null) {
        return [];
      }

      final List<dynamic> accountsList = accountsJson as List<dynamic>;
      final result = accountsList
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      return result;
    } catch (e) {
      // Log error while retrieving saved accounts
      // ignore: avoid_print
      debugPrint('AccountManagerService.getSavedAccounts error: $e');
      return [];
    }
  }

  /// Save account credentials after successful login
  Future<void> saveAccount({
    required String userId,
    required String email,
    required String password,
    required String displayName,
    String? photoUrl,
    required String userType,
  }) async {
    try {
      final accounts = await getSavedAccounts();

      // Check if account already exists
      final existingIndex = accounts.indexWhere(
        (acc) => acc['userId'] == userId,
      );

      // Password goes to encrypted secure storage, never to the
      // SharedPreferences-backed accounts list.
      await _store.write(_passwordKey(userId), password);

      final accountData = {
        'userId': userId,
        'email': email,
        'displayName': displayName,
        'photoUrl': photoUrl,
        'userType': userType,
        'lastUsed': DateTime.now().toIso8601String(),
      };

      if (existingIndex >= 0) {
        // Update existing account
        accounts[existingIndex] = accountData;
      } else {
        // Add new account
        accounts.add(accountData);
      }

      await CacheHelper.saveData(key: _accountsKey, value: accounts);

      await CacheHelper.saveData(key: _activeAccountKey, value: userId);
    } catch (e) {}
  }

  /// Switch to a different saved account. The password is checked before
  /// the current user is signed out, so a wrong or missing password never
  /// leaves the app logged out. Pass [password] after a
  /// [SwitchResult.needsPassword] to use (and remember) what the user typed.
  Future<SwitchResult> switchAccount(String userId, {String? password}) async {
    final accounts = await getSavedAccounts();
    final index = accounts.indexWhere((acc) => acc['userId'] == userId);
    if (index < 0) return SwitchResult.failed;
    final account = accounts[index]..remove('password');
    final email = account['email'] as String? ?? '';

    final candidates = <String>[];
    void add(String? p) {
      if (p != null && p.isNotEmpty && !candidates.contains(p)) candidates.add(p);
    }

    if (password != null) {
      add(password);
    } else {
      add(await _store.read(_passwordKey(userId)));
      add(await _store.read(_legacySharedKey));
      final legacyPlain = accounts[index]['password'];
      if (legacyPlain is String) add(legacyPlain);
    }
    if (candidates.isEmpty) return SwitchResult.needsPassword;

    for (final p in candidates) {
      final bool ok;
      try {
        ok = await _verify(email, p);
      } catch (e) {
        debugPrint('AccountManagerService.switchAccount check failed: $e');
        return SwitchResult.failed;
      }
      if (!ok) continue;
      try {
        await _signOut();
        await _signIn(email, p);
      } catch (e) {
        debugPrint('AccountManagerService.switchAccount sign-in failed: $e');
        return SwitchResult.failed;
      }
      await _store.write(_passwordKey(userId), p);
      account['lastUsed'] = DateTime.now().toIso8601String();
      accounts[index] = account;
      await CacheHelper.saveData(key: _accountsKey, value: accounts);
      await CacheHelper.saveData(key: _activeAccountKey, value: userId);
      return SwitchResult.ok;
    }
    return SwitchResult.needsPassword;
  }

  /// Remove an account from saved accounts
  Future<void> removeAccount(String userId) async {
    try {
      final accounts = await getSavedAccounts();
      accounts.removeWhere((acc) => acc['userId'] == userId);

      await _store.delete(_passwordKey(userId));
      await CacheHelper.saveData(key: _accountsKey, value: accounts);

      // If removed account was active, clear active account
      final activeAccountId = await CacheHelper.getData(key: _activeAccountKey);
      if (activeAccountId == userId) {
        await CacheHelper.removeData(key: _activeAccountKey);
      }
    } catch (e) {}
  }

  /// Get currently active account ID
  Future<String?> getActiveAccountId() async {
    try {
      return await CacheHelper.getData(key: _activeAccountKey);
    } catch (e) {
      // Log error getting active account id
      // ignore: avoid_print
      debugPrint('AccountManagerService.getActiveAccountId error: $e');
      return null;
    }
  }

  /// Check if user has multiple accounts
  Future<bool> hasMultipleAccounts() async {
    final accounts = await getSavedAccounts();
    return accounts.length > 1;
  }

  /// Get account count
  Future<int> getAccountCount() async {
    final accounts = await getSavedAccounts();
    return accounts.length;
  }

  /// Update account photo
  Future<void> updateAccountPhoto(String userId, String? photoUrl) async {
    try {
      final accounts = await getSavedAccounts();
      final index = accounts.indexWhere((acc) => acc['userId'] == userId);

      if (index >= 0) {
        accounts[index]['photoUrl'] = photoUrl;
        await CacheHelper.saveData(key: _accountsKey, value: accounts);
      }
    } catch (e) {}
  }

  /// Clear all saved accounts (for logout all)
  Future<void> clearAllAccounts() async {
    try {
      final accounts = await getSavedAccounts();
      for (final acc in accounts) {
        final id = acc['userId'];
        if (id is String) {
          await _store.delete(_passwordKey(id));
        }
      }
      await _store.delete(_legacySharedKey);
      await CacheHelper.removeData(key: _accountsKey);
      await CacheHelper.removeData(key: _activeAccountKey);
      await _signOut();
    } catch (e) {}
  }
}
