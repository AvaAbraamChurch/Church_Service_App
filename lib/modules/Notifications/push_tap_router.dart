import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/models/notification_model.dart';
import '../../core/models/user/user_model.dart';
import '../../core/repositories/users_reopsitory.dart';
import '../../core/services/coupon_notification_router.dart';
import 'notification_target.dart';

/// Opens the screen a tapped push notification is about (any type other than
/// coupons, which CouponNotificationRouter handles itself).
class PushTapRouter {
  PushTapRouter({
    GlobalKey<NavigatorState>? navigatorKey,
    Future<UserModel?> Function()? loadMe,
  }) : _nav = navigatorKey ?? appNavigatorKey,
       _loadMe = loadMe ?? _defaultLoadMe;

  final GlobalKey<NavigatorState> _nav;
  final Future<UserModel?> Function() _loadMe;

  static Future<UserModel?> _defaultLoadMe() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return UsersRepository().getUserById(uid);
  }

  /// Whether [data] names something to open.
  static bool handles(Map<String, dynamic> data) =>
      resolveNotificationTarget(_model(data)) != NotificationTarget.details;

  static NotificationModel _model(Map<String, dynamic> data) =>
      NotificationModel(
        id: '',
        title: '',
        body: '',
        timestamp: DateTime.now(),
        type: data['type']?.toString(),
        data: data,
      );

  Future<void> open(Map<String, dynamic> data) async {
    try {
      final n = _model(data);
      final t = resolveNotificationTarget(n);
      if (t == NotificationTarget.details || t == NotificationTarget.coupons) {
        return;
      }
      final me = await _loadMe();
      final nav = _nav.currentState;
      if (me == null || nav == null) return;
      final screen = screenForTarget(t, n, me);
      if (screen != null) {
        unawaited(nav.push(MaterialPageRoute(builder: (_) => screen)));
      }
    } catch (e) {
      debugPrint('PushTapRouter.open failed: $e');
    }
  }
}
