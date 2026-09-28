import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../network/local/cache_helper.dart';

/// Service to manage multiple user accounts and switching between them
class AccountManagerService {
  static const String _accountsKey = 'saved_accounts';
  static const String _activeAccountKey = 'active_account_id';

  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// OS-backed encrypted storage (Keychain on iOS, EncryptedSharedPreferences
  /// on Android) for account passwords. Plain SharedPreferences is NOT
  /// encrypted, so credentials must never be written there.
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static String _passwordKey(String userId) => 'account_pw_\$userId';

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
      await _secureStorage.write(key: _passwordKey(userId), value: password);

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

  /// Switch to a different saved account
  Future<bool> switchAccount(String userId) async {
    try {
      final accounts = await getSavedAccounts();
      final account = accounts.firstWhere(
        (acc) => acc['userId'] == userId,
        orElse: () => {},
      );

      if (account.isEmpty) {
        return false;
      }

      // Get credentials before signing out. Passwords live in secure
      // storage; fall back to (and migrate) any legacy password written by
      // older app versions into SharedPreferences.
      final email = account['email'] as String;
      String? password = await _secureStorage.read(key: _passwordKey(userId));
      if (password == null && account['password'] is String) {
        password = account['password'] as String;
        await _secureStorage.write(key: _passwordKey(userId), value: password);
      }
      if (password == null) {
        // No stored credentials for this account; cannot switch silently.
        return false;
      }
      account.remove('password');

      try {
        // Sign out current user
        await _auth.signOut();

        // Sign in with saved credentials
        await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );

        // Update last used timestamp
        account['lastUsed'] = DateTime.now().toIso8601String();
        final index = accounts.indexWhere((acc) => acc['userId'] == userId);
        accounts[index] = account;

        await CacheHelper.saveData(key: _accountsKey, value: accounts);
        await CacheHelper.saveData(key: _activeAccountKey, value: userId);
        return true;
      } catch (authError) {
        // If sign-in failed, user is now signed out
        // We can't rollback to previous account without their password
        // Just return false and let the UI handle it
        return false;
      }
    } catch (e) {
      // Log error switching account
      // ignore: avoid_print
      debugPrint('AccountManagerService.switchAccount error: $e');
      return false;
    }
  }

  /// Remove an account from saved accounts
  Future<void> removeAccount(String userId) async {
    try {
      final accounts = await getSavedAccounts();
      accounts.removeWhere((acc) => acc['userId'] == userId);

      await _secureStorage.delete(key: _passwordKey(userId));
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
          await _secureStorage.delete(key: _passwordKey(id));
        }
      }
      await CacheHelper.removeData(key: _accountsKey);
      await CacheHelper.removeData(key: _activeAccountKey);
      await _auth.signOut();
    } catch (e) {}
  }
}
