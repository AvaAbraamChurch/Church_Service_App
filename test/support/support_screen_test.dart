import 'package:church/modules/Support/support_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('wa.me needs the Egyptian country code', () {
    expect(SupportScreen.waNumber('01270464705'), '201270464705');
    expect(SupportScreen.waNumber('+20 127 046 4705'), '201270464705');
  });

  testWidgets('FAQ expands; form opens WhatsApp with type + message', (
    t,
  ) async {
    final opened = <Uri>[];
    await t.pumpWidget(
      MaterialApp(
        home: SupportScreen(
          openUri: (u) async {
            opened.add(u);
            return true;
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('support-faq-0')));
    await t.pumpAndSettle();
    expect(find.textContaining('خادم الفصل هو اللي بيضيف'), findsOneWidget);

    await t.scrollUntilVisible(
      find.byKey(const Key('support-send-whatsapp')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('support-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('support-send-whatsapp')));
    await t.pumpAndSettle();
    expect(opened, isEmpty); // empty message → nothing opened
    expect(find.text('اكتب رسالتك الأول'), findsOneWidget);

    await t.enterText(find.byKey(const Key('support-message')), 'مش قادر أدخل');
    await t.scrollUntilVisible(
      find.byKey(const Key('support-send-whatsapp')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('support-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('support-send-whatsapp')));
    await t.pumpAndSettle();
    final u = opened.single;
    expect(u.host, 'wa.me');
    expect(u.path, '/201270464705');
    expect(u.queryParameters['text'], contains('مش قادر أدخل'));
    expect(
      u.queryParameters['text'],
      contains('[استفسار عن الكوبونات والمسابقات]'),
    );
  });
}
