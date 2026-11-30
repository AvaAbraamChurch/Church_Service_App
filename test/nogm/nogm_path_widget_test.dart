import 'package:church/modules/Home/Nogm/nogm_path_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester t, int points, int target) =>
      t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: NogmPathWidget(starPoints: points, starTarget: target))));

  for (final c in [(0, 100, 0), (24, 100, 0), (50, 100, 2), (80, 100, 3), (100, 100, 4), (150, 100, 4)]) {
    testWidgets('(${c.$1}, ${c.$2}) highlights station ${c.$3}', (t) async {
      await pump(t, c.$1, c.$2);
      expect(find.byKey(Key('nogm-current-${c.$3}')), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        expect(find.byKey(Key('nogm-node-$i-reached')),
            i <= c.$3 ? findsOneWidget : findsNothing,
            reason: 'node $i');
      }
    });
  }

  testWidgets('the star is highlighted only at 100%', (t) async {
    await pump(t, 99, 100);
    expect(find.byKey(const Key('nogm-star-lit')), findsNothing);
    await pump(t, 100, 100);
    expect(find.byKey(const Key('nogm-star-lit')), findsOneWidget);
  });

  testWidgets('a zero target does not crash or light the star', (t) async {
    await pump(t, 10, 0);
    expect(find.byKey(const Key('nogm-star-lit')), findsNothing);
    expect(find.byKey(const Key('nogm-current-0')), findsOneWidget);
  });

  testWidgets('shows the numbers', (t) async {
    await pump(t, 37, 100);
    expect(find.textContaining('37'), findsWidgets);
    expect(find.textContaining('100'), findsWidgets);
  });
}
