import 'package:church/core/models/bible/bible_book_info.dart';
import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/models/bible/bible_sections.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('every book of each testament is in exactly one section', () {
    for (final (t, sections) in [
      (Testament.old, oldTestamentSections),
      (Testament.newT, newTestamentSections),
    ]) {
      final ids = BibleBookInfo.all
          .where((b) => b.testament == t)
          .map((b) => b.id)
          .toList();
      final listed = [for (final s in sections) ...s.bookIds];
      expect(listed.toSet().length, listed.length, reason: 'duplicates');
      expect(unsectioned(ids, sections), isEmpty);
      expect(listed.toSet(), ids.toSet());
    }
  });

  test('opened chapters are counted once per book', () async {
    SharedPreferences.setMockInitialValues({});
    await BiblePrefs.saveLastRead('GEN', 1);
    await BiblePrefs.saveLastRead('GEN', 1);
    await BiblePrefs.saveLastRead('GEN', 2);
    await BiblePrefs.markChapterRead('JHN', 3);
    expect(await BiblePrefs.readCounts(['GEN', 'JHN', 'EXO']), {
      'GEN': 2,
      'JHN': 1,
      'EXO': 0,
    });
  });
}
