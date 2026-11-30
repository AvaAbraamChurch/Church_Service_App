import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;

import '../../modules/Store/points_history_screen.dart';
import '../models/family_scope.dart';

/// App-wide navigator key (attached to the root [MaterialApp]).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Opens the signed-in child's coupon history when a coupon notification
/// is tapped. Never throws.
class CouponNotificationRouter {
  CouponNotificationRouter({
    required this.navigatorKey,
    FirebaseFirestore? firestore,
    String? Function()? currentUid,
    @visibleForTesting this.screenBuilder,
  })  : _firestore = firestore,
        _currentUid = currentUid;

  final GlobalKey<NavigatorState> navigatorKey;
  final FirebaseFirestore? _firestore;
  final String? Function()? _currentUid;
  /// Test seam: the real screen needs initialized Firebase (remote config).
  final Widget Function(String childId, String childName, FamilyScope scope)?
      screenBuilder;

  /// Cold-start tap data, held until the home screen is up (the splash
  /// screen would otherwise wipe a route pushed over it).
  static Map<String, dynamic>? _pending;

  /// Opens every non-coupon notification (set in main to PushTapRouter).
  static Future<void> Function(Map<String, dynamic> data)? otherTaps;

  /// Whether a tap on [data] has somewhere to go.
  static bool Function(Map<String, dynamic> data) canOpenOther = (_) => false;

  static void setPending(Map<String, dynamic> data) => _pending = data;

  static bool get hasPending => _pending != null;

  /// Returns the pending link once; later calls return null.
  static Map<String, dynamic>? takePending() {
    final d = _pending;
    _pending = null;
    return d;
  }

  /// Opens the pending link (if any), exactly once.
  Future<void> openPending() async {
    final d = takePending();
    if (d != null) await open(d);
  }

  /// Local-notification payload for a coupon notification.
  /// Local-notification payload for a push with [data], or null.
  static String? payloadForData(Map<String, dynamic> data) {
    if (isCouponUpdate(data)) return payloadFor(data['userId']?.toString());
    if (canOpenOther(data)) return 'push:${jsonEncode(data)}';
    return null;
  }

  static String payloadFor(String? userId) =>
      (userId == null || userId.isEmpty)
          ? 'coupon_update'
          : 'coupon_update:$userId';

  /// Parses a local-notification payload into router data, or null when it
  /// is not a coupon payload.
  static Map<String, dynamic>? dataFromPayload(String? payload) {
    if (payload == null) return null;
    if (payload.startsWith('push:')) {
      try {
        final d = jsonDecode(payload.substring(5));
        return d is Map ? Map<String, dynamic>.from(d) : null;
      } catch (_) {
        return null;
      }
    }
    if (payload == 'coupon_update') return {'type': 'coupon_update'};
    if (payload.startsWith('coupon_update:')) {
      final uid = payload.substring('coupon_update:'.length);
      return {'type': 'coupon_update', if (uid.isNotEmpty) 'userId': uid};
    }
    return null;
  }

  static bool isCouponUpdate(Map<String, dynamic> data) =>
      data['type'] == 'coupon_update' || data['screen'] == 'points_history';

  Future<void> open(Map<String, dynamic> data) async {
    try {
      if (!isCouponUpdate(data)) {
        await otherTaps?.call(data);
        return;
      }
      final uid = (_currentUid ?? () => FirebaseAuth.instance.currentUser?.uid)();
      if (uid == null || uid.isEmpty) return;
      final target = data['userId']?.toString();
      if (target != null && target.isNotEmpty && target != uid) return;

      final snap = await (_firestore ?? FirebaseFirestore.instance)
          .collection('users')
          .doc(uid)
          .get();
      final userData = snap.data();
      if (!snap.exists || userData == null) return;

      final nav = navigatorKey.currentState;
      if (nav == null) return;
      final name =
          (userData['fullName'] ?? userData['name'] ?? '').toString();
      // Not awaited: completes only when the screen is popped.
      unawaited(nav.push(MaterialPageRoute(
        builder: (_) {
          final scope = FamilyScope.fromUserData(userData);
          return screenBuilder?.call(uid, name, scope) ??
              PointsHistoryScreen(
                  childId: uid, childName: name, scope: scope);
        },
      )));
    } catch (e) {
      debugPrint('CouponNotificationRouter.open failed: $e');
    }
  }
}

/// Shared tap handler for the (singleton) local notifications plugin. Every
/// `initialize` call on that plugin must pass this, otherwise the last
/// initialize overwrites the callback.
void onLocalNotificationResponse(NotificationResponse response) {
  final data = CouponNotificationRouter.dataFromPayload(response.payload);
  if (data != null) {
    unawaited(CouponNotificationRouter(navigatorKey: appNavigatorKey).open(data));
  }
}
