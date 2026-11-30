import 'package:flutter/material.dart';

import '../../core/models/notification_model.dart';
import '../../core/models/user/user_model.dart';
import '../../core/utils/gender_enum.dart';
import '../../core/utils/userType_enum.dart';
import '../Birthdays/birthdays_screen.dart';
import '../Chat/conversations_list_screen.dart';
import '../Curriculum/child_lessons_screen.dart';
import '../Curriculum/weekly_lessons_screen.dart';
import '../Home/Bible/sessions/bible_session_screen.dart';
import '../Home/Bible/sessions/bible_sessions_screen.dart';
import '../Attendance/attendance_screen.dart';
import '../Home/Hymns/hymn_recitation_widgets.dart';
import '../Home/Hymns/hymns_screen.dart';
import '../Home/Liturgy/liturgy_screen.dart';
import '../Home/Nogm/nogm_home_screen.dart';
import '../Store/order_tracking_screen.dart';
import '../Statistics/absent_children_screen.dart';
import '../../core/models/family_scope.dart';

/// Where tapping a notification should take the user.
enum NotificationTarget {
  coupons,
  nogm,
  bibleSession,
  messages,
  lessons,
  orders,
  hymns,
  recitationReview,
  attendance,
  liturgy,
  birthdays,

  /// Weekly absence alert → «الغايبين» for that family.
  absence,

  /// Nothing to open — show the full text instead.
  details,
}

extension NotificationTargetX on NotificationTarget {
  /// Button label in the details sheet / card hint.
  String get openLabel => switch (this) {
    NotificationTarget.coupons => 'عرض سجل الكوبونات',
    NotificationTarget.nogm => 'افتح نجم الميلاد',
    NotificationTarget.bibleSession => 'افتح جلسة القراءة',
    NotificationTarget.messages => 'افتح المحادثات',
    NotificationTarget.lessons => 'افتح الدروس',
    NotificationTarget.orders => 'تتبع طلباتك',
    NotificationTarget.hymns => 'افتح الألحان',
    NotificationTarget.recitationReview => 'اسمع التسميعات',
    NotificationTarget.attendance => 'افتح الحضور',
    NotificationTarget.liturgy => 'افتح القداس',
    NotificationTarget.birthdays => 'أعياد الميلاد',
    NotificationTarget.absence => 'عرض الغايبين',
    NotificationTarget.details => '',
  };
}

/// Decides the target from `data.screen`, then `type`, then `actionUrl`.
NotificationTarget resolveNotificationTarget(NotificationModel n) {
  final d = n.data ?? const <String, dynamic>{};
  final key = [
    d['screen'],
    d['type'],
    n.type,
    n.actionUrl,
  ].whereType<Object>().map((e) => e.toString().toLowerCase()).join(' ');
  bool has(String s) => key.contains(s);
  if (has('coupon') || has('points_history')) return NotificationTarget.coupons;
  if (has('nogm')) return NotificationTarget.nogm;
  if (has('biblesession') || has('bible_session')) {
    return NotificationTarget.bibleSession;
  }
  if (has('hymn_review')) return NotificationTarget.recitationReview;
  if (has('absence')) return NotificationTarget.absence;
  if (has('attendance')) return NotificationTarget.attendance;
  if (has('liturgy')) return NotificationTarget.liturgy;
  if (has('message') || has('chat')) return NotificationTarget.messages;
  if (has('lesson') || has('curriculum')) return NotificationTarget.lessons;
  if (has('order') || has('store')) return NotificationTarget.orders;
  if (has('hymn') || has('recitation')) return NotificationTarget.hymns;
  if (has('birthday')) return NotificationTarget.birthdays;
  return NotificationTarget.details;
}

/// The id of the Bible session a notification points to, if any.
String? bibleSessionIdOf(NotificationModel n) {
  final id = n.data?['sessionId']?.toString();
  if (id != null && id.isNotEmpty) return id;
  final m = RegExp(r'[?&]id=([^&]+)').firstMatch(n.actionUrl ?? '');
  return m?.group(1);
}

/// The family an absence alert is about (`data.userClass` + `userGender`).
FamilyScope? absenceFamilyOf(NotificationModel n) {
  final c = n.data?['userClass']?.toString().trim() ?? '';
  final g = n.data?['userGender']?.toString().trim() ?? '';
  if (c.isEmpty || g.isEmpty) return null;
  return FamilyScope(userClass: c, userGender: g);
}

/// Builds the screen for [t] (null for coupons/details, handled elsewhere).
Widget? screenForTarget(
  NotificationTarget t,
  NotificationModel n,
  UserModel user,
) {
  final staff = user.userType != UserType.child;
  switch (t) {
    case NotificationTarget.nogm:
      return NogmHomeScreen(user: user);
    case NotificationTarget.bibleSession:
      final id = bibleSessionIdOf(n);
      return id == null
          ? BibleSessionsScreen(user: user)
          : BibleSessionScreen(user: user, sessionId: id);
    case NotificationTarget.messages:
      return const ConversationsListScreen();
    case NotificationTarget.lessons:
      return staff
          ? WeeklyLessonsScreen(user: user)
          : ChildLessonsScreen(user: user);
    case NotificationTarget.orders:
      return const OrderTrackingScreen();
    case NotificationTarget.hymns:
      return const HymnsScreen();
    case NotificationTarget.recitationReview:
      return staff
          ? HymnRecitationsReviewScreen(reviewer: user)
          : const HymnsScreen();
    case NotificationTarget.attendance:
      return AttendanceScreen(
        userId: user.id,
        userType: user.userType,
        userClass: user.userClass,
        gender: user.gender,
      );
    case NotificationTarget.liturgy:
      return LiturgyScreen(user: user);
    case NotificationTarget.birthdays:
      return BirthdaysScreen(userGender: user.gender.code);
    case NotificationTarget.absence:
      return AbsentChildrenScreen(viewer: user, initialFamily: absenceFamilyOf(n));
    case NotificationTarget.coupons:
    case NotificationTarget.details:
      return null;
  }
}
