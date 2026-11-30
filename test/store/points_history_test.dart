import 'package:church/core/models/family_scope.dart';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/modules/Store/points_history_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  testWidgets('each entry shows its reason in readable white', (t) async {
    final db = FakeFirebaseFirestore();
    const scope = FamilyScope(userClass: 'X', userGender: 'M');
    Future<void> tx(String reason, int pts, String type) =>
        db.collection('pointsTransactions').add({
          'userId': 'k1',
          ...scope.stampFields,
          'points': pts,
          'type': type,
          'reason': reason,
          'createdAt': Timestamp.fromDate(DateTime(2026, 11, 17, 9)),
        });
    await tx('حضور القداس', 10, 'MANUAL_ADDITION');
    await tx('', 5, 'MANUAL_ADDITION');

    await t.pumpWidget(MaterialApp(
      home: PointsHistoryScreen(
        childId: 'k1',
        childName: 'Test',
        scope: scope,
        pointsService: CouponPointsService(
          firestore: db,
          notifier: CouponNotifier(sender: ({
            required userId,
            required title,
            required body,
            required data,
            required type,
            fcmTokens,
          }) async {}),
        ),
      ),
    ));
    await t.pumpAndSettle();

    final reasons = t.widgetList<Text>(find.byKey(const Key('points-reason')));
    expect(reasons.map((w) => w.data), ['حضور القداس', 'تعديل يدوي (إضافة)']);
    expect(reasons.first.style!.color, Colors.white);
  });
}
