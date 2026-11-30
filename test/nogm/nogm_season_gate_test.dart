import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/modules/Home/Nogm/nogm_season_gate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore fs;
  setUp(() => fs = FakeFirebaseFirestore());

  Future<void> pump(WidgetTester t, DateTime now) async {
    await t.pumpWidget(MaterialApp(
      home: NogmSeasonGate(
        repository: NogmRepository(firestore: fs),
        now: () => now,
        builder: (s) => Text('btn-${s.id}'),
      ),
    ));
    await t.pumpAndSettle();
  }

  Future<void> season({bool active = true}) =>
      fs.collection('nogmSeasons').doc('2026').set({
        'title': 'x',
        'isActive': active,
        'starTarget': 100,
        'startsAt': Timestamp.fromDate(DateTime(2026, 11, 20)),
        'endsAt': Timestamp.fromDate(DateTime(2027, 1, 20)),
      });

  testWidgets('hidden with no season', (t) async {
    await pump(t, DateTime(2026, 12, 1));
    expect(find.textContaining('btn-'), findsNothing);
  });

  testWidgets('shown inside the window of an active season', (t) async {
    await season();
    await pump(t, DateTime(2026, 12, 1));
    expect(find.text('btn-2026'), findsOneWidget);
  });

  testWidgets('hidden outside the window or when inactive', (t) async {
    await season();
    await pump(t, DateTime(2027, 3, 1));
    expect(find.textContaining('btn-'), findsNothing);
    await fs.collection('nogmSeasons').doc('2026').update({'isActive': false});
    await pump(t, DateTime(2026, 12, 1));
    expect(find.textContaining('btn-'), findsNothing);
  });
}
