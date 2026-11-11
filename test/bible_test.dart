import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/services/bible/bible_search_engine.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:church/core/utils/bible/bible_reference_parser.dart';
import 'package:church/modules/Home/Bible/bible_reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BibleData data;
  setUpAll(() async {
    data = await BibleRepository.instance.load();
  });

  test('asset loads all books and verses', () {
    expect(data.bible.books.length, 75);
    expect(data.bible.verseCount, 35794);
    expect(stripDiacritics(data.bible.book('JHN')!.chapter(3)!.verse(16)!.text),
        contains('أحب الله العالم'));
    expect(data.bible.book('PSA')!.chapters.length, 151);
  });

  test('reference parsing', () {
    String? p(String s) =>
        BibleReferenceParser.parse(s, bible: data.bible)?.passage?.toString();
    expect(p('يو ٣: ١٦'), 'يوحنا 3: 16');
    expect(p('1 كو 13: 4-7'), 'كورنثوس الأولى 13: 4-7');
    expect(p('مز 23'), 'المزامير 23');
    expect(p('يه 3'), 'يهوذا 1: 3');
    expect(BibleReferenceParser.parse('يو 30', bible: data.bible)!.error,
        isNotNull);
    expect(BibleReferenceParser.parse('محبة', bible: data.bible), isNull);
  });

  test('word search: diacritics-insensitive, phrase, whole word, scope', () {
    final s = data.search;
    expect(s.search(const BibleSearchQuery(text: 'محبه')).total, greaterThan(100));
    final phrase = s.search(const BibleSearchQuery(
        text: 'الله محبة', mode: BibleSearchMode.exactPhrase));
    expect(phrase.hits.map((h) => '${h.bookId} ${h.chapter}:${h.verse}'),
        ['1JN 4:8', '1JN 4:16']);
    final whole = s.search(const BibleSearchQuery(text: 'قلب', wholeWord: true)).total;
    final sub = s.search(const BibleSearchQuery(text: 'قلب')).total;
    expect(whole, lessThan(sub));
    final nt = s.search(const BibleSearchQuery(
        text: 'الراعي الصالح', scope: BibleSearchScope.newTestament));
    expect(nt.hits.every((h) => data.bible.book(h.bookId)!.testament == Testament.newT),
        isTrue);
  });

  testWidgets('chapter view renders verses and reports taps', (tester) async {
    final book = data.bible.book('JHN')!;
    int? tapped;
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: BibleChapterView(
            book: book,
            chapter: book.chapter(3)!,
            fontSize: 18,
            tashkeel: false,
            focusVerse: 16,
            highlight: const BibleSearchQuery(text: 'العالم'),
            onVerseTap: (v) => tapped = v,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('لأنه هكذا أحب الله', findRichText: true), findsOneWidget);
    await tester.tap(find.textContaining('لأنه هكذا أحب الله', findRichText: true));
    expect(tapped, 16);
  });
}
