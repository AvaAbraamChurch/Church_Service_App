import 'package:church/modules/Home/Nogm/nogm_badges_row.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('hidden when the user has no badges', (t) async {
    final fs = FakeFirebaseFirestore();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: NogmBadgesRow(userId: 'c1', firestore: fs)))));
    await t.pumpAndSettle();
    expect(find.text('الأوسمة'), findsNothing);
  });

  testWidgets('lists the badge titles', (t) async {
    final fs = FakeFirebaseFirestore();
    await fs.collection('users').doc('c1').collection('badges').doc('nogm_2026').set(
        {'title': 'نجم الميلاد', 'seasonId': '2026'});
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: NogmBadgesRow(userId: 'c1', firestore: fs)))));
    await t.pumpAndSettle();
    expect(find.text('الأوسمة'), findsOneWidget);
    expect(find.text('نجم الميلاد'), findsOneWidget);
  });
}
