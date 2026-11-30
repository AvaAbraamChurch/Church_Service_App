import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget w) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: ListView(children: [w])),
      ),
    );

void main() {
  testWidgets('menu tile shows title, subtitle and taps', (t) async {
    var taps = 0;
    await t.pumpWidget(_app(StitchMenuTile(
      key: const Key('tile'),
      icon: Icons.church_rounded,
      colors: const [Colors.teal, Colors.green],
      title: 'القداس',
      subtitle: 'تسجيل حضور القداس الإلهي',
      onTap: () => taps++,
    )));
    expect(find.text('القداس'), findsOneWidget);
    expect(find.text('تسجيل حضور القداس الإلهي'), findsOneWidget);
    await t.tap(find.byKey(const Key('tile')));
    expect(taps, 1);
    // Light text on the dark Stitch card.
    final title = t.widget<Text>(find.text('القداس'));
    expect(title.style?.color, Colors.white);
  });

  testWidgets('menu tile badge shows only when positive', (t) async {
    await t.pumpWidget(_app(const StitchMenuTile(
      icon: Icons.request_page_rounded,
      colors: [Colors.teal, Colors.teal],
      title: 'طلبات',
      badge: 3,
    )));
    expect(find.text('3'), findsOneWidget);
    await t.pumpWidget(_app(const StitchMenuTile(
      icon: Icons.request_page_rounded,
      colors: [Colors.teal, Colors.teal],
      title: 'طلبات',
    )));
    expect(find.text('0'), findsNothing);
  });

  testWidgets('section label and banner render readable text', (t) async {
    await t.pumpWidget(_app(Column(children: const [
      StitchSectionLabel('أنواع الحضور'),
      StitchBanner(
        title: 'أهلاً، اندرو',
        subtitle: 'اختر نوع الحضور لتسجيله',
        icon: Icons.how_to_reg_rounded,
      ),
    ])));
    expect(t.widget<Text>(find.text('أنواع الحضور')).style?.color, Stitch.gold);
    expect(t.widget<Text>(find.text('أهلاً، اندرو')).style?.color, Colors.white);
    expect(find.text('اختر نوع الحضور لتسجيله'), findsOneWidget);
  });

  testWidgets('page header: title, subtitle, back pops, trailing action', (t) async {
    var refreshed = 0;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => Directionality(
                    textDirection: TextDirection.rtl,
                    child: Scaffold(
                      appBar: StitchPageHeader(
                        title: 'المسابقات',
                        subtitle: 'اختبر معرفتك واكسب كوبونات',
                        icon: Icons.sports_score,
                        actions: [
                          IconButton(
                            key: const Key('refresh'),
                            onPressed: () => refreshed++,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                      body: const SizedBox(),
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.text('المسابقات')).style?.color, Colors.white);
    expect(find.text('اختبر معرفتك واكسب كوبونات'), findsOneWidget);
    await t.tap(find.byKey(const Key('refresh')));
    expect(refreshed, 1);
    await t.tap(find.byKey(const Key('stitch-back')));
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });
}
