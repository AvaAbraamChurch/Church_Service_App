import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/services/bible/bible_search_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

/// Loaded Bible text plus its search index.
class BibleData {
  final Bible bible;
  final BibleSearchEngine search;
  const BibleData(this.bible, this.search);
}

/// Loads the bundled Arabic Bible (St-Takla.org, Van Dyck with diacritics)
/// once per app run. Fully offline — no Firestore reads for scripture text.
///
/// The asset is gzip-compressed JSON (~1.7 MB, ~8 MB uncompressed) and is
/// decoded + indexed off the UI thread on mobile via [compute].
class BibleRepository {
  BibleRepository._();
  static final BibleRepository instance = BibleRepository._();

  static const String assetPath = 'assets/bible/bible_ar_svd.json.gz';

  Future<BibleData>? _loading;
  BibleData? _data;

  /// Already-loaded data, or null if [load] has not completed yet.
  BibleData? get loaded => _data;

  Future<BibleData> load() => _loading ??= _load().catchError(
        (Object e, StackTrace st) {
          _loading = null; // allow a retry after a failure
          Error.throwWithStackTrace(e, st);
        },
      );

  Future<BibleData> _load() async {
    final bytes = await rootBundle.load(assetPath);
    final data = await compute(
      _decodeAndIndex,
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    _data = data;
    return data;
  }

  static BibleData _decodeAndIndex(Uint8List gz) {
    final raw = GZipDecoder().decodeBytes(gz);
    final json = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
    final bible = Bible.fromJson(json);
    return BibleData(bible, BibleSearchEngine(bible));
  }
}

/// Small per-device reading preferences (last position, font, tashkeel,
/// recent searches). Not synced — purely a convenience.
class BiblePrefs {
  BiblePrefs._();

  static const _kLastBook = 'bible_last_book';
  static const _kLastChapter = 'bible_last_chapter';
  static const _kFontSize = 'bible_font_size';
  static const _kTashkeel = 'bible_show_tashkeel';
  static const _kRecent = 'bible_recent_searches';

  static const double defaultFontSize = 20;
  static const double minFontSize = 14;
  static const double maxFontSize = 34;

  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  static Future<BiblePassage?> lastRead() async {
    final p = await _p;
    final b = p.getString(_kLastBook);
    final c = p.getInt(_kLastChapter);
    if (b == null || c == null) return null;
    return BiblePassage(bookId: b, chapter: c);
  }

  static Future<void> saveLastRead(String bookId, int chapter) async {
    final p = await _p;
    await p.setString(_kLastBook, bookId);
    await p.setInt(_kLastChapter, chapter);
    await markChapterRead(bookId, chapter);
  }

  static String _readKey(String bookId) => 'bible_read_$bookId';

  /// Remembers that [chapter] of [bookId] was opened (drives the per-book
  /// progress on the Bible home).
  static Future<void> markChapterRead(String bookId, int chapter) async {
    final p = await _p;
    final key = _readKey(bookId);
    final list = p.getStringList(key) ?? const <String>[];
    final c = '$chapter';
    if (list.contains(c)) return;
    await p.setStringList(key, [...list, c]);
  }

  /// Number of distinct chapters opened, per book id.
  static Future<Map<String, int>> readCounts(Iterable<String> bookIds) async {
    final p = await _p;
    return {
      for (final id in bookIds)
        id: (p.getStringList(_readKey(id)) ?? const <String>[]).length,
    };
  }

  static Future<double> fontSize() async =>
      (await _p).getDouble(_kFontSize) ?? defaultFontSize;

  static Future<void> setFontSize(double v) async =>
      (await _p).setDouble(_kFontSize, v);

  static Future<bool> showTashkeel() async =>
      (await _p).getBool(_kTashkeel) ?? true;

  static Future<void> setShowTashkeel(bool v) async =>
      (await _p).setBool(_kTashkeel, v);

  static Future<List<String>> recentSearches() async =>
      (await _p).getStringList(_kRecent) ?? const [];

  static Future<void> addRecentSearch(String q) async {
    final t = q.trim();
    if (t.isEmpty) return;
    final p = await _p;
    final list = [...(p.getStringList(_kRecent) ?? const <String>[])]
      ..remove(t)
      ..insert(0, t);
    await p.setStringList(_kRecent, list.take(8).toList());
  }

  static Future<void> clearRecentSearches() async =>
      (await _p).remove(_kRecent);
}
