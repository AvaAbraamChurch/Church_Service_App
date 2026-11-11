import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/utils/family_query.dart';
import 'package:church/core/repositories/local_points_repository.dart';

/// Thrown when a manual coupon award would push a child over the weekly cap.
class CouponWeeklyLimitException implements Exception {
  final int cap;
  final int alreadyGiven;
  final int requested;
  const CouponWeeklyLimitException({
    required this.cap,
    required this.alreadyGiven,
    required this.requested,
  });

  /// Coupons still available to this child for the current week.
  int get remaining {
    final r = cap - alreadyGiven;
    return r < 0 ? 0 : r;
  }

  @override
  String toString() =>
      'CouponWeeklyLimitException(cap: $cap, given: $alreadyGiven, requested: $requested)';
}

/// Coupon Points Service for managing user points (with offline support)
class CouponPointsService {
  final FirebaseFirestore _firestore;
  final LocalPointsRepository _localRepo;
  final Connectivity _connectivity;

  CouponPointsService({
    FirebaseFirestore? firestore,
    LocalPointsRepository? localRepo,
    Connectivity? connectivity,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _localRepo = localRepo ?? LocalPointsRepository(),
        _connectivity = connectivity ?? Connectivity();

  /// Points calculation rules
  /// 1 point = $1.00 (points are the transaction currency)
  static const double POINTS_VALUE = 1.0; // Each point worth $1.00

  /// Maximum NET manual attendance coupons a single child may receive per week
  /// (week starts on Friday). Deductions offset additions, so removing points
  /// frees the budget back up.
  static const int weeklyManualCouponCap = 100;

  /// Start of the current coupon week: most recent Friday at 00:00 local time.
  static DateTime weekStartFriday([DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final daysSinceFriday = (today.weekday - DateTime.friday + 7) % 7;
    return today.subtract(Duration(days: daysSinceFriday));
  }

  /// Net manual points (additions minus deductions) a child has received since
  /// the start of the current week. Used to enforce [weeklyManualCouponCap].
  ///
  /// [scope] is the family of the child being read (not the viewer).
  Future<int> weeklyNetManualPoints(
    String userId, {
    required FamilyScope scope,
  }) async {
    final weekStart = weekStartFriday();
    final snap = await _firestore
        .collection('pointsTransactions')
        .where('userId', isEqualTo: userId)
        .inFamily(scope)
        .get();
    int net = 0;
    for (final doc in snap.docs) {
      final data = doc.data();
      final type = data['type'];
      if (type != 'MANUAL_ADDITION' && type != 'MANUAL_DEDUCTION') continue;
      final ts = data['createdAt'];
      if (ts is! Timestamp) continue; // pending server timestamp -> skip
      if (ts.toDate().isBefore(weekStart)) continue;
      final pts = data['points'];
      net += (pts is num) ? pts.toInt() : 0;
    }
    return net;
  }

  /// Check if device is online
  Future<bool> _isOnline() async {
    final result = await _connectivity.checkConnectivity();
    return result.contains(ConnectivityResult.mobile) ||
        result.contains(ConnectivityResult.wifi) ||
        result.contains(ConnectivityResult.ethernet);
  }

  /// Calculate points earned from order total
  /// Points earned equal the order total (1 point per $1)
  int calculatePointsEarned(double orderTotal) {
    return orderTotal.floor();
  }

  /// Calculate discount from points
  /// Direct conversion: points = dollars (1 point = $1)
  double calculatePointsDiscount(int points) {
    return points.toDouble();
  }

  /// Get user's current points (including pending local adjustments)
  Future<int> getUserPoints(String userId, {bool includePending = true}) async {
    int onlinePoints = 0;
    try {
      DocumentSnapshot<Map<String, dynamic>> userDoc;
      try {
        // Bounded server read: if the device is "connected" but has no real
        // internet, a plain get() can hang, so time it out and fall back to
        // the local Firestore cache instead of blocking the UI.
        userDoc = await _firestore
            .collection('users')
            .doc(userId)
            .get()
            .timeout(const Duration(seconds: 4));
      } on TimeoutException {
        userDoc = await _firestore
            .collection('users')
            .doc(userId)
            .get(const GetOptions(source: Source.cache));
      }
      if (userDoc.exists) {
        onlinePoints = userDoc.data()?['couponPoints'] as int? ?? 0;
      }
    } catch (_) {
      // Fully offline with no cached copy — fall through to local adjustment.
    }
    final localAdjustment =
        includePending ? _localRepo.getLocalBalanceAdjustment(userId) : 0;
    return onlinePoints + localAdjustment;
  }

  /// Check if user has enough points
  Future<bool> hasEnoughPoints(String userId, int requiredPoints) async {
    final currentPoints = await getUserPoints(userId);
    return currentPoints >= requiredPoints;
  }

  /// Deduct points from user
  Future<void> deductPoints(String userId, int points, {String? orderId}) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final userRef = _firestore.collection('users').doc(userId);
        final userDoc = await transaction.get(userRef);

        if (!userDoc.exists) {
          throw Exception('User not found');
        }

        final currentPoints = (userDoc.data() as Map<String, dynamic>)['couponPoints'] as int? ?? 0;

        if (currentPoints < points) {
          throw Exception('Insufficient points');
        }

        final newPoints = currentPoints - points;
        transaction.update(userRef, {
          'couponPoints': newPoints,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // Log the transaction
        if (orderId != null) {
          final transactionRef = _firestore.collection('pointsTransactions').doc();
          transaction.set(transactionRef, {
            'userId': userId,
            ...FamilyScope.fromUserData(
                    userDoc.data() as Map<String, dynamic>)
                .stampFields,
            'orderId': orderId,
            'points': -points,
            'type': 'DEDUCTION',
            'reason': 'Order purchase',
            'previousBalance': currentPoints,
            'newBalance': newPoints,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (e) {
      throw Exception('Failed to deduct points: $e');
    }
  }

  /// Add points to user (e.g., for completed orders) - with offline support
  Future<void> addPoints(String userId, int points,
      {String? orderId, String? reason}) async {
    final isOnline = await _isOnline();

    if (!isOnline) {
      // Save to local storage for later sync
      await _localRepo.savePendingTransaction(
        userId: userId,
        points: points,
        type: 'ADDITION',
        reason: reason ?? (orderId != null ? 'Order cashback' : 'Points addition'),
        orderId: orderId,
      );
      return;
    }

    try {
      await _firestore.runTransaction((transaction) async {
        final userRef = _firestore.collection('users').doc(userId);
        final userDoc = await transaction.get(userRef);

        if (!userDoc.exists) {
          throw Exception('User not found');
        }

        final currentPoints = (userDoc.data() as Map<String, dynamic>)['couponPoints'] as int? ?? 0;
        final newPoints = currentPoints + points;

        transaction.update(userRef, {
          'couponPoints': newPoints,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // Log the transaction
        if (orderId != null) {
          final transactionRef = _firestore.collection('pointsTransactions').doc();
          transaction.set(transactionRef, {
            'userId': userId,
            ...FamilyScope.fromUserData(
                    userDoc.data() as Map<String, dynamic>)
                .stampFields,
            'orderId': orderId,
            'points': points,
            'type': 'ADDITION',
            'reason': reason ?? 'Order cashback',
            'previousBalance': currentPoints,
            'newBalance': newPoints,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (e) {
      // If online but failed, save locally
      await _localRepo.savePendingTransaction(
        userId: userId,
        points: points,
        type: 'ADDITION',
        reason: reason ?? (orderId != null ? 'Order cashback' : 'Points addition'),
        orderId: orderId,
      );
    }
  }

  /// Get points transaction history
  Stream<List<Map<String, dynamic>>> watchUserTransactions(
    String userId, {
    required FamilyScope scope,
  }) {
    return _firestore
        .collection('pointsTransactions')
        .where('userId', isEqualTo: userId)
        .inFamily(scope)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => {
                  'id': doc.id,
                  ...doc.data(),
                })
            .toList());
  }

  /// Calculate maximum discount available from points
  /// For children, points can cover the entire order (no limit)
  double getMaximumDiscount(int availablePoints, double orderTotal) {
    final maxPointsDiscount = calculatePointsDiscount(availablePoints);
    // Children can use points to pay for entire order
    return maxPointsDiscount > orderTotal ? orderTotal : maxPointsDiscount;
  }

  /// Calculate points needed for a specific discount amount
  int getPointsForDiscount(double discountAmount) {
    return discountAmount.ceil();
  }

  /// Check if user has enough points to cover order total
  bool canCoverOrderWithPoints(int availablePoints, double orderTotal) {
    return availablePoints >= orderTotal.ceil();
  }

  /// Set points for a user (can be positive or negative adjustment)
  /// Used by servants/super servants to manually adjust points - with offline support
  Future<void> setPoints(
    String userId,
    int pointsToAdjust,
    String reason,
    String adjustedBy,
  ) async {
    final isOnline = await _isOnline();

    if (!isOnline) {
      // Save to local storage for later sync
      await _localRepo.savePendingTransaction(
        userId: userId,
        points: pointsToAdjust,
        type: pointsToAdjust >= 0 ? 'MANUAL_ADDITION' : 'MANUAL_DEDUCTION',
        reason: reason,
        adjustedBy: adjustedBy,
      );
      return;
    }

    // Enforce the weekly per-child cap on manual additions. Deductions never
    // exceed it, so only positive awards are checked. If the cap query itself
    // fails we proceed rather than block the servant.
    if (pointsToAdjust > 0) {
      try {
        // One read of the child's user doc to learn the family to scope by.
        final childDoc =
            await _firestore.collection('users').doc(userId).get();
        final childData = childDoc.data();
        if (childData == null) {
          throw StateError('child not found; cannot scope the weekly cap');
        }
        final alreadyGiven = await weeklyNetManualPoints(
          userId,
          scope: FamilyScope.fromUserData(childData),
        );
        if (alreadyGiven + pointsToAdjust > weeklyManualCouponCap) {
          throw CouponWeeklyLimitException(
            cap: weeklyManualCouponCap,
            alreadyGiven: alreadyGiven,
            requested: pointsToAdjust,
          );
        }
      } on CouponWeeklyLimitException {
        rethrow;
      } catch (_) {
        // Couldn't verify the cap; allow the award to proceed.
      }
    }

    try {
      // Firestore transactions require a live server round-trip (the offline
      // cache can't serve them), so bound it with a timeout — otherwise a
      // "connected but no internet" state hangs this call, and it runs once
      // per child when awarding attendance points.
      await _firestore.runTransaction((transaction) async {
        final userRef = _firestore.collection('users').doc(userId);
        final userDoc = await transaction.get(userRef);

        if (!userDoc.exists) {
          throw Exception('User not found');
        }

        final currentPoints = (userDoc.data() as Map<String, dynamic>)['couponPoints'] as int? ?? 0;
        final newPoints = currentPoints + pointsToAdjust;

        // Prevent negative points
        if (newPoints < 0) {
          throw Exception('Points cannot be negative');
        }

        transaction.update(userRef, {
          'couponPoints': newPoints,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // Log the transaction
        final transactionRef = _firestore.collection('pointsTransactions').doc();
        transaction.set(transactionRef, {
          'userId': userId,
          ...FamilyScope.fromUserData(userDoc.data() as Map<String, dynamic>)
              .stampFields,
          'points': pointsToAdjust,
          'type': pointsToAdjust >= 0 ? 'MANUAL_ADDITION' : 'MANUAL_DEDUCTION',
          'reason': reason,
          'adjustedBy': adjustedBy,
          'previousBalance': currentPoints,
          'newBalance': newPoints,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }).timeout(const Duration(seconds: 8));
    } catch (e) {
      // Online check passed but the write failed or timed out (e.g. Wi-Fi with
      // no real internet). Queue the change locally for later sync and do NOT
      // rethrow — so callers awarding points to many children in a loop never
      // freeze or break. The pending transaction is picked up by
      // PointsSyncService when real connectivity returns.
      await _localRepo.savePendingTransaction(
        userId: userId,
        points: pointsToAdjust,
        type: pointsToAdjust >= 0 ? 'MANUAL_ADDITION' : 'MANUAL_DEDUCTION',
        reason: reason,
        adjustedBy: adjustedBy,
      );
    }
  }

  /// Bulk set points for multiple users
  /// Used by servants/super servants to reward attendance with points
  Future<Map<String, dynamic>> bulkSetPoints(
    List<String> userIds,
    int pointsToAdjust,
    String reason,
    String adjustedBy,
  ) async {
    int successCount = 0;
    int failCount = 0;
    List<String> failedUserIds = [];

    for (final userId in userIds) {
      try {
        await setPoints(userId, pointsToAdjust, reason, adjustedBy);
        successCount++;
      } catch (e) {
        failCount++;
        failedUserIds.add(userId);
      }
    }

    return {
      'successCount': successCount,
      'failCount': failCount,
      'failedUserIds': failedUserIds,
      'totalProcessed': userIds.length,
    };
  }

  /// Get user's points transaction history (paginated)
  Future<List<Map<String, dynamic>>> getUserTransactionHistory(
    String userId, {
    required FamilyScope scope,
    int limit = 50,
  }) async {
    try {
      final snapshot = await _firestore
          .collection('pointsTransactions')
          .where('userId', isEqualTo: userId)
          .inFamily(scope)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs
          .map((doc) => {
                'id': doc.id,
                ...doc.data(),
              })
          .toList();
    } catch (e) {
      throw Exception('Failed to get transaction history: $e');
    }
  }
}

