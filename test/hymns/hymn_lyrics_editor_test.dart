import 'package:church/modules/Home/Hymns/hymn_quarters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<HymnLyricsController> pump(
    WidgetTester t, {
    String? coptic,
    String? arabic,
  }) async {
    final c = HymnLyricsController()..load(coptic: coptic, arabic: arabic);
    addTearDown(c.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(child: HymnLyricsEditor(controller: c)),
          ),
        ),
      ),
    );
    return c;
  }

  testWidgets('existing hymn opens one card per ربع, labelled', (t) async {
    await pump(t, coptic: 'A\n\nB', arabic: 'ع1\n\nع2');
    expect(find.text('الربع الأول'), findsOneWidget);
    expect(find.text('الربع الثاني'), findsOneWidget);
    expect(find.text('إضافة الربع الثالث'), findsOneWidget);
  });

  testWidgets('one big block offers to split, then saves aligned', (t) async {
    final c = await pump(
      t,
      coptic: 'c1\nc2\nc3\nc4\nc5\nc6',
      arabic: 'a1\na2\na3\na4\na5\na6',
    );
    await t.tap(find.byKey(const Key('hymn-split-2')));
    await t.pump();
    expect(c.length, 3);
    expect(c.texts.coptic, 'c1\nc2\n\nc3\nc4\n\nc5\nc6');
    expect(c.texts.arabic, 'a1\na2\n\na3\na4\n\na5\na6');
  });

  testWidgets('add, type, warn about a missing language, delete', (t) async {
    final c = await pump(t, coptic: 'A', arabic: 'ع1');
    await t.tap(find.byKey(const Key('hymn-quarter-add')));
    await t.pump();
    await t.enterText(find.byKey(const Key('hymn-q1-coptic')), 'B');
    await t.pump();
    expect(find.textContaining('ناقص لغة'), findsOneWidget);
    await t.enterText(find.byKey(const Key('hymn-q1-arabic')), 'ع2');
    await t.pump();
    expect(find.textContaining('ناقص لغة'), findsNothing);
    expect(c.texts.coptic, 'A\n\nB');
    await t.ensureVisible(find.byKey(const Key('hymn-quarter-del-0')));
    await t.tap(find.byKey(const Key('hymn-quarter-del-0')));
    await t.pump();
    expect(c.texts.coptic, 'B');
  });
}
