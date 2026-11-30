import 'package:church/core/models/notification_model.dart';
import 'package:church/modules/Notifications/notification_target.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/modules/Statistics/absent_children_screen.dart';
import 'package:flutter_test/flutter_test.dart';

NotificationModel _n({String? type, Map<String, dynamic>? data, String? url}) =>
    NotificationModel(
      id: 'n',
      title: 't',
      body: 'b',
      timestamp: DateTime(2026),
      type: type,
      data: data,
      actionUrl: url,
    );

void main() {
  test('each notification type opens the right place', () {
    expect(
      resolveNotificationTarget(_n(type: 'coupon_update')),
      NotificationTarget.coupons,
    );
    expect(
      resolveNotificationTarget(_n(type: 'nogm', data: {'screen': 'nogm'})),
      NotificationTarget.nogm,
    );
    expect(
      resolveNotificationTarget(
        _n(type: 'bible_session', data: {'sessionId': 's9'}),
      ),
      NotificationTarget.bibleSession,
    );
    expect(
      resolveNotificationTarget(_n(type: 'servant_message')),
      NotificationTarget.messages,
    );
    expect(
      resolveNotificationTarget(_n(type: 'announcement')),
      NotificationTarget.details,
    );
    expect(
      resolveNotificationTarget(_n(data: {'screen': 'lessons'})),
      NotificationTarget.lessons,
    );
    expect(
      resolveNotificationTarget(_n(type: 'birthday')),
      NotificationTarget.birthdays,
    );
    expect(resolveNotificationTarget(_n()), NotificationTarget.details);
  });

  test('bible session id from data or actionUrl', () {
    expect(bibleSessionIdOf(_n(data: {'sessionId': 'a1'})), 'a1');
    expect(bibleSessionIdOf(_n(url: 'bibleSession?id=b2')), 'b2');
    expect(bibleSessionIdOf(_n()), isNull);
  });

  test('child ↔ servant interaction types open the right place', () {
    expect(resolveNotificationTarget(_n(type: 'hymn_recitation', data: {'screen': 'hymn_review'})),
        NotificationTarget.recitationReview);
    expect(resolveNotificationTarget(_n(type: 'hymn_recitation', data: {'screen': 'hymns'})),
        NotificationTarget.hymns);
    expect(resolveNotificationTarget(_n(type: 'attendance_request', data: {'screen': 'attendance_requests'})),
        NotificationTarget.attendance);
    expect(resolveNotificationTarget(_n(type: 'liturgy', data: {'screen': 'liturgy'})),
        NotificationTarget.liturgy);
    expect(resolveNotificationTarget(_n(type: 'chat_message', data: {'screen': 'messages'})),
        NotificationTarget.messages);
    expect(resolveNotificationTarget(_n(type: 'order', data: {'screen': 'orders'})),
        NotificationTarget.orders);
    expect(resolveNotificationTarget(_n(type: 'lesson', data: {'screen': 'lessons'})),
        NotificationTarget.lessons);
  });

  test('absence alert opens «الغايبين» on its family', () {
    final n = _n(
      type: 'absence_alert',
      data: {
        'type': 'absence_alert',
        'userClass': 'أسرة مارمرقس',
        'userGender': 'M',
        'week': '2026-11-28',
      },
    );
    expect(resolveNotificationTarget(n), NotificationTarget.absence);
    expect(NotificationTarget.absence.openLabel, 'عرض الغايبين');
    final me = UserModel.fromMap(
      {'fullName': 'خادم', 'userType': 'SV', 'userClass': 'X', 'gender': 'M'},
      id: 'sv',
    );
    final screen = screenForTarget(NotificationTarget.absence, n, me);
    expect(screen, isA<AbsentChildrenScreen>());
    expect(
      (screen as AbsentChildrenScreen).initialFamily,
      const FamilyScope(userClass: 'أسرة مارمرقس', userGender: 'M'),
    );
  });

  test('absence alert without a family still opens the screen', () {
    final n = _n(type: 'absence_alert');
    final me = UserModel.fromMap(
      {'fullName': 'خادم', 'userType': 'SV', 'userClass': 'X', 'gender': 'M'},
      id: 'sv',
    );
    final screen = screenForTarget(NotificationTarget.absence, n, me);
    expect((screen as AbsentChildrenScreen).initialFamily, isNull);
  });
}
