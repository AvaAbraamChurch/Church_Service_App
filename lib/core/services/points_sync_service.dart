import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/repositories/local_points_repository.dart';
import 'package:church/core/services/coupon_notifier.dart';

/// Service for syncing pending points transactions from local storage to Firestore
class PointsSyncService {
  final FirebaseFirestore _firestore;
  final LocalPointsRepository _localRepo;
  final Connectivity _connectivity;
  final CouponNotifier _notifier;

  /// Upper bound on how long [syncPendingTransactions] waits for the
  /// coupon notifications it started before returning.
  final Duration _notifyTimeout;

  /// Notification futures started by the current sync run(s); each removes
  /// itself when done.
  final Set<Future<void>> _inFlightNotifications = {};

  PointsSyncService({
    FirebaseFirestore? firestore,
    LocalPointsRepository? localRepo,
    Connectivity? connectivity,
    CouponNotifier? notifier,
    Duration notifyTimeout = const Duration(seconds: 20),
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _localRepo = localRepo ?? LocalPointsRepository(),
        _connectivity = connectivity ?? Connectivity(),
        _notifier = notifier ?? CouponNotifier(),
        _notifyTimeout = notifyTimeout;

  /// Check if device is online
  Future<bool> _isOnline() async {
    final result = await _connectivity.checkConnectivity();
    return result.contains(ConnectivityResult.mobile) ||
        result.contains(ConnectivityResult.wifi) ||
        result.contains(ConnectivityResult.ethernet);
  }

  /// Sync all pending points transactions
  Future<Map<String, dynamic>> syncPendingTransactions() async {
    if (!await _isOnline()) {
      return {
        'success': false,
        'message': 'Device is offline',
        'synced': 0,
        'failed': 0,
      };
    }

    final pending = _localRepo.getPendingTransactions();
    if (pending.isEmpty) {
      return {
        'success': true,
        'message': 'No pending transactions',
        'synced': 0,
        'failed': 0,
      };
    }

    int synced = 0;
    int failed = 0;
    final List<String> errors = [];

    for (final transaction in pending) {
      try {
        await _syncSingleTransaction(transaction);
        await _localRepo.deletePending(transaction['key'] as String);
        synced++;
      } catch (e) {
        failed++;
        errors.add('${transaction['key']}: $e');
        await _localRepo.incrementRetryCount(transaction['key'] as String);
      }
    }

    // Background isolates (Workmanager) may be killed as soon as we return,
    // so give in-flight notifications a bounded chance to finish.
    await _awaitNotifications();

    return {
      'success': failed == 0,
      'message': failed == 0
          ? 'All transactions synced successfully'
          : 'Some transactions failed to sync',
      'synced': synced,
      'failed': failed,
      'errors': errors,
    };
  }

  /// Waits for notifications started during this sync, bounded by
  /// [_notifyTimeout]. Never throws: failures and timeouts are only logged.
  Future<void> _awaitNotifications() async {
    if (_inFlightNotifications.isEmpty) return;
    try {
      await Future.wait(_inFlightNotifications.toList())
          .timeout(_notifyTimeout);
    } catch (e) {
      debugPrint('coupon notifications not fully delivered before sync end: $e');
    }
  }

  /// Sync a single pending transaction
  Future<void> _syncSingleTransaction(Map<String, dynamic> transaction) async {
    final userId = transaction['userId'] as String;
    final points = transaction['points'] as int;
    final type = transaction['type'] as String;
    final reason = transaction['reason'] as String;
    final orderId = transaction['orderId'] as String?;
    final adjustedBy = transaction['adjustedBy'] as String?;

    int? syncedBalance;
    String? syncedTxId;
    await _firestore.runTransaction((firestoreTransaction) async {
      final userRef = _firestore.collection('users').doc(userId);
      final userDoc = await firestoreTransaction.get(userRef);

      if (!userDoc.exists) {
        throw Exception('User not found: $userId');
      }

      final currentPoints = (userDoc.data() as Map<String, dynamic>)['couponPoints'] as int? ?? 0;
      final newPoints = currentPoints + points;

      // Prevent negative points
      if (newPoints < 0) {
        throw Exception('Points would be negative for user $userId');
      }
      syncedBalance = newPoints;

      firestoreTransaction.update(userRef, {
        'couponPoints': newPoints,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Log the transaction
      final transactionRef = _firestore.collection('pointsTransactions').doc();
      syncedTxId = transactionRef.id;
      firestoreTransaction.set(transactionRef, {
        'userId': userId,
        ...FamilyScope.fromUserData(userDoc.data() as Map<String, dynamic>)
            .stampFields,
        'orderId': orderId,
        'points': points,
        'type': type,
        'reason': reason,
        'adjustedBy': adjustedBy,
        'previousBalance': currentPoints,
        'newBalance': newPoints,
        'createdAt': FieldValue.serverTimestamp(),
        'syncedAt': FieldValue.serverTimestamp(),
        'wasOffline': true,
      });
    });

    // Only manual servant adjustments notify the child (never order cashback
    // etc.). Must not affect the sync result; syncPendingTransactions awaits
    // these (bounded) before returning.
    if (type == 'MANUAL_ADDITION' ||
        type == 'MANUAL_DEDUCTION' ||
        type == 'MANUAL_CORRECTION') {
      late final Future<void> pending;
      pending = _notifier
          .notify(
            userId: userId,
            delta: points,
            reason: reason,
            newBalance: syncedBalance!,
            transactionId: syncedTxId,
          )
          .catchError((Object e) {
        debugPrint('coupon notification failed: $e');
      }).whenComplete(() => _inFlightNotifications.remove(pending));
      _inFlightNotifications.add(pending);
    }
  }

  /// Sync pending transactions for a specific user
  Future<Map<String, dynamic>> syncPendingForUser(String userId) async {
    if (!await _isOnline()) {
      return {
        'success': false,
        'message': 'Device is offline',
        'synced': 0,
        'failed': 0,
      };
    }

    final pending = _localRepo.getPendingForUser(userId);
    if (pending.isEmpty) {
      return {
        'success': true,
        'message': 'No pending transactions for this user',
        'synced': 0,
        'failed': 0,
      };
    }

    int synced = 0;
    int failed = 0;
    final List<String> errors = [];

    for (final transaction in pending) {
      try {
        await _syncSingleTransaction(transaction);
        await _localRepo.deletePending(transaction['key'] as String);
        synced++;
      } catch (e) {
        failed++;
        errors.add('${transaction['key']}: $e');
        await _localRepo.incrementRetryCount(transaction['key'] as String);
      }
    }

    return {
      'success': failed == 0,
      'message': failed == 0
          ? 'All transactions synced successfully'
          : 'Some transactions failed to sync',
      'synced': synced,
      'failed': failed,
      'errors': errors,
    };
  }

  /// Get sync status
  Future<Map<String, dynamic>> getSyncStatus() async {
    final isOnline = await _isOnline();
    final stats = _localRepo.getStatistics();
    final pendingCount = _localRepo.getPendingCount();

    return {
      'isOnline': isOnline,
      'pendingCount': pendingCount,
      'canSync': isOnline && pendingCount > 0,
      'statistics': stats,
    };
  }

  /// Auto-sync when connectivity is restored
  Stream<Map<String, dynamic>> watchAndSync() async* {
    await for (final connectivityResult in _connectivity.onConnectivityChanged) {
      final isOnline = connectivityResult.contains(ConnectivityResult.mobile) ||
          connectivityResult.contains(ConnectivityResult.wifi) ||
          connectivityResult.contains(ConnectivityResult.ethernet);

      if (isOnline) {
        // Wait a bit for connection to stabilize
        await Future.delayed(const Duration(seconds: 2));

        final result = await syncPendingTransactions();
        yield result;
      } else {
        yield {
          'success': false,
          'message': 'Device is offline',
          'synced': 0,
          'failed': 0,
        };
      }
    }
  }

  /// Retry failed transactions
  Future<Map<String, dynamic>> retryFailedTransactions() async {
    if (!await _isOnline()) {
      return {
        'success': false,
        'message': 'Device is offline',
        'synced': 0,
        'failed': 0,
      };
    }

    final failed = _localRepo.getFailedItems();
    if (failed.isEmpty) {
      return {
        'success': true,
        'message': 'No failed transactions to retry',
        'synced': 0,
        'failed': 0,
      };
    }

    int synced = 0;
    int stillFailed = 0;
    final List<String> errors = [];

    for (final transaction in failed) {
      try {
        await _syncSingleTransaction(transaction);
        await _localRepo.deletePending(transaction['key'] as String);
        synced++;
      } catch (e) {
        stillFailed++;
        errors.add('${transaction['key']}: $e');
        await _localRepo.incrementRetryCount(transaction['key'] as String);
      }
    }

    return {
      'success': stillFailed == 0,
      'message': stillFailed == 0
          ? 'All failed transactions synced successfully'
          : 'Some transactions still failed',
      'synced': synced,
      'failed': stillFailed,
      'errors': errors,
    };
  }

  /// Clear all pending transactions (dangerous!)
  Future<void> clearAllPending() async {
    await _localRepo.clearAllPending();
  }

  /// Delete old pending transactions
  Future<int> cleanupOldTransactions({int olderThanDays = 30}) async {
    return await _localRepo.deleteOldPending(olderThanDays: olderThanDays);
  }
}

