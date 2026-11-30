import 'package:church/core/styles/responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester t, Size size, {double textScale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      MaterialApp(
        builder: (_, c) => AppResponsiveShell(child: c),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Text(
              '${ctx.screenSize.name}|${ctx.pageMargin}',
              key: const Key('probe'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('a phone fills the width', (t) async {
    await pump(t, const Size(400, 800));
    expect(t.getSize(find.byType(Scaffold)).width, 400);
    expect(find.text('phone|16.0'), findsOneWidget);
  });

  testWidgets('a wide screen is capped at the readable width', (t) async {
    await pump(t, const Size(1200, 800));
    expect(t.getSize(find.byType(Scaffold)).width, Breakpoints.maxContent);
  });

  testWidgets('a tablet gets bigger margins', (t) async {
    await pump(t, const Size(700, 900));
    expect(find.text('tablet|24.0'), findsOneWidget);
  });

  testWidgets('huge system font scale is clamped', (t) async {
    await pump(t, const Size(400, 800), textScale: 2.5);
    final mq = MediaQuery.of(t.element(find.byKey(const Key('probe'))));
    expect(mq.textScaler.scale(10), closeTo(13, 0.01));
  });
}
