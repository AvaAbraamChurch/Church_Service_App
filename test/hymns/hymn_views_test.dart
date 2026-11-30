import 'package:church/core/models/hymn_model.dart';
import 'package:church/core/models/hymn_recitation.dart';
import 'package:church/modules/Home/Hymns/hymn_library_view.dart';
import 'package:church/modules/Home/Hymns/hymn_player_bar.dart';
import 'package:church/modules/Home/Hymns/hymn_reader_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _h = HymnModel(
  id: 'h1',
  title: 'Khen efran',
  arabicTitle: 'خين أفران',
  copticTitle: 'Ϧⲉⲛ ⲫ̀ⲣⲁⲛ',
  occasion: 'القداس',
  copticLyrics: 'Ϧⲉⲛ ⲫ̀ⲣⲁⲛ\n\nⲟⲩⲛⲟⲩϯ',
  copticArlyrics: 'خين إفران\n\nأو نوتي',
  arabicLyrics: 'باسم الآب\n\nإله واحد',
);

Widget _wrap(Widget w) => MaterialApp(
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: w),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('helpers: verses, scripts, interleave, speed cycle, time', () {
    expect(hymnVerses('a\n\n  \n\nb'), ['a', 'b']);
    expect(availableScripts(_h), HymnScript.values);
    expect(canInterleave(_h, HymnScript.values.toSet()), isTrue);
    expect(
      canInterleave(
        const HymnModel(
          id: 'x',
          title: '',
          arabicTitle: '',
          copticTitle: '',
          copticLyrics: 'a\n\nb',
          arabicLyrics: 'a',
        ),
        {HymnScript.coptic, HymnScript.arabic},
      ),
      isFalse,
    );
    expect(nextHymnRate(1.0), 1.25);
    expect(nextHymnRate(1.25), 0.75);
    expect(nextHymnRate(0.75), 1.0);
    expect(formatHymnTime(const Duration(minutes: 3, seconds: 5)), '03:05');
  });

  test('groupHymns: dedupes, blank occasion → ألحان عامة, ordered', () {
    final g = groupHymns(const [
      HymnModel(
        id: 'b',
        title: '',
        arabicTitle: 'ب',
        copticTitle: '',
        order: 2,
      ),
      HymnModel(
        id: 'a',
        title: '',
        arabicTitle: 'أ',
        copticTitle: '',
        order: 1,
      ),
      HymnModel(id: 'a', title: '', arabicTitle: 'dup', copticTitle: ''),
      HymnModel(
        id: 'k',
        title: '',
        arabicTitle: 'ك',
        copticTitle: '',
        occasion: 'كيهك',
      ),
    ]);
    expect(g.keys, ['ألحان عامة', 'كيهك']);
    expect(g['ألحان عامة']!.map((h) => h.id), ['a', 'b']);
  });

  testWidgets('reader: Coptic first and biggest; toggles and A+ persist', (
    t,
  ) async {
    await t.pumpWidget(_wrap(const HymnReaderView(hymn: _h)));
    await t.pumpAndSettle();
    // Interleaved by default: Coptic line is first in each verse card.
    final coptic = t.widget<Text>(find.text('Ϧⲉⲛ ⲫ̀ⲣⲁⲛ').last);
    final arabic = t.widget<Text>(find.text('باسم الآب'));
    expect(coptic.style!.fontSize, greaterThan(arabic.style!.fontSize!));
    expect(
      t.getTopLeft(find.text('Ϧⲉⲛ ⲫ̀ⲣⲁⲛ').last).dy,
      lessThan(t.getTopLeft(find.text('باسم الآب')).dy),
    );

    await t.tap(find.byKey(const Key('hymn-font-up')));
    await t.pumpAndSettle();
    expect(await HymnReaderPrefs.scale(), closeTo(1.1, 0.001));
    final bigger = t.widget<Text>(find.text('Ϧⲉⲛ ⲫ̀ⲣⲁⲛ').last);
    expect(bigger.style!.fontSize, closeTo(28 * 1.1, 0.01));

    await t.tap(find.byKey(const Key('hymn-script-arabic')));
    await t.pumpAndSettle();
    expect(find.text('باسم الآب'), findsNothing);
    expect(await HymnReaderPrefs.shown(), isNot(contains(HymnScript.arabic)));

    await t.tap(find.byKey(const Key('hymn-interleave')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hymn-lyrics-coptic')), findsOneWidget);
  });

  testWidgets('library: progress for children, filter and status', (t) async {
    HymnModel? opened;
    await t.pumpWidget(
      _wrap(
        HymnLibraryView(
          hymns: const [
            _h,
            HymnModel(
              id: 'k1',
              title: '',
              arabicTitle: 'طاي شوري',
              copticTitle: '',
              occasion: 'كيهك',
            ),
          ],
          recitations: const {
            'h1': HymnRecitation(
              id: 'h1_c1',
              hymnId: 'h1',
              hymnTitle: '',
              childId: 'c1',
              childName: '',
              userClass: 'X',
              userGender: 'M',
              audioUrl: 'u',
              status: HymnRecitation.approved,
            ),
          },
          isChild: true,
          onOpen: (h) => opened = h,
          onCopticLesson: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('حفظت 1 من 2 لحناً'), findsOneWidget);
    expect(find.text('تم الحفظ'), findsOneWidget);
    await t.tap(find.byKey(const Key('hymn-occasion-كيهك')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hymn-card-h1')), findsNothing);
    await t.tap(find.byKey(const Key('hymn-card-k1')));
    expect(opened?.id, 'k1');
  });
}
