/// Full-text search over the Arabic Bible.
///
/// * Diacritic-insensitive and spelling-tolerant (أ/إ/آ → ا, ى/ئ → ي,
///   ة → ه, ؤ → و) — "محبه" finds "مَحَبَّةٌ".
/// * Modes: all words (any order), any word, exact phrase.
/// * Whole-word option that still accepts the attached Arabic prefixes
///   و / ف / ب / ك / ل / ال / لل ("قلب" matches "وَبِالْقَلْبِ" but not "قلبي").
/// * Scope: whole Bible, Old/New Testament, deuterocanonical books, a chosen
///   set of books, and a chapter range when a single book is chosen.
/// * Per-book counts for filter chips; results in canonical order.
///
/// Pure Dart — no Flutter imports.
library;

import '../../models/bible/bible_models.dart';
import '../../utils/bible/arabic_text.dart';

enum BibleSearchMode { allWords, anyWord, exactPhrase }

enum BibleSearchScope { all, oldTestament, newTestament, deuterocanonical }

class BibleSearchQuery {
  final String text;
  final BibleSearchMode mode;
  final bool wholeWord;
  final BibleSearchScope scope;

  /// When non-empty, only these books are searched ([scope] is ignored).
  final Set<String> bookIds;

  /// Only applied when exactly one book is selected in [bookIds].
  final int? chapterFrom;
  final int? chapterTo;

  const BibleSearchQuery({
    required this.text,
    this.mode = BibleSearchMode.allWords,
    this.wholeWord = false,
    this.scope = BibleSearchScope.all,
    this.bookIds = const {},
    this.chapterFrom,
    this.chapterTo,
  });

  BibleSearchQuery copyWith({
    String? text,
    BibleSearchMode? mode,
    bool? wholeWord,
    BibleSearchScope? scope,
    Set<String>? bookIds,
    int? Function()? chapterFrom,
    int? Function()? chapterTo,
  }) =>
      BibleSearchQuery(
        text: text ?? this.text,
        mode: mode ?? this.mode,
        wholeWord: wholeWord ?? this.wholeWord,
        scope: scope ?? this.scope,
        bookIds: bookIds ?? this.bookIds,
        chapterFrom: chapterFrom != null ? chapterFrom() : this.chapterFrom,
        chapterTo: chapterTo != null ? chapterTo() : this.chapterTo,
      );

  bool get hasFilters =>
      mode != BibleSearchMode.allWords ||
      wholeWord ||
      scope != BibleSearchScope.all ||
      bookIds.isNotEmpty;
}

class BibleSearchHit {
  final String bookId;
  final int chapter;
  final int verse;
  final String text;
  const BibleSearchHit(this.bookId, this.chapter, this.verse, this.text);

  BiblePassage get passage =>
      BiblePassage(bookId: bookId, chapter: chapter, verseStart: verse);
}

class BibleSearchResults {
  final List<BibleSearchHit> hits;

  /// Total matches (may exceed hits.length when truncated).
  final int total;

  /// bookId → number of matching verses (in canonical book order).
  final Map<String, int> countsByBook;
  final bool truncated;

  const BibleSearchResults({
    required this.hits,
    required this.total,
    required this.countsByBook,
    required this.truncated,
  });

  static const empty =
      BibleSearchResults(hits: [], total: 0, countsByBook: {}, truncated: false);
}

/// Compiled matcher for one query, shared by search and highlighting.
class _Matcher {
  final List<String> terms;
  final List<RegExp>? patterns; // whole-word mode
  final BibleSearchMode mode;

  _Matcher._(this.terms, this.patterns, this.mode);

  static const _letter = r'[ء-ي0-9a-z]';

  factory _Matcher(BibleSearchQuery q) {
    final norm = normalizeForSearch(q.text);
    var terms = q.mode == BibleSearchMode.exactPhrase
        ? (norm.isEmpty ? <String>[] : [norm])
        : norm.split(' ').where((t) => t.isNotEmpty).toSet().toList();
    // A lone letter as a substring matches nearly every verse — ignore it
    // unless the user asked for whole words.
    if (!q.wholeWord && terms.length > 1) {
      terms = terms.where((t) => t.length > 1).toList();
    }
    List<RegExp>? patterns;
    if (q.wholeWord) {
      patterns = [for (final t in terms) _wordPattern(t)];
    }
    return _Matcher._(terms, patterns, q.mode);
  }

  /// Whole word, allowing attached prefixes و/ف + ب/ك/ل + ال, and the
  /// contracted "لل" form of "ل + ال" ("للرب" for "الرب").
  static RegExp _wordPattern(String term) {
    final alts = <String>[RegExp.escape(term)];
    if (term.startsWith('ال') && term.length > 2) {
      alts.add('لل${RegExp.escape(term.substring(2))}');
    }
    return RegExp(
      '(?<!$_letter)(?:[وف]?(?:[بكل])?(?:ال)?)(?:${alts.join('|')})(?!$_letter)',
    );
  }

  bool get isEmpty => terms.isEmpty;

  bool _termMatches(String text, int i) => patterns != null
      ? patterns![i].hasMatch(text)
      : text.contains(terms[i]);

  bool matches(String normText) {
    if (terms.isEmpty) return false;
    if (mode == BibleSearchMode.anyWord) {
      for (var i = 0; i < terms.length; i++) {
        if (_termMatches(normText, i)) return true;
      }
      return false;
    }
    for (var i = 0; i < terms.length; i++) {
      if (!_termMatches(normText, i)) return false;
    }
    return true;
  }

  /// Match ranges inside [normText] (normalized coordinates).
  List<(int, int)> ranges(String normText) {
    final out = <(int, int)>[];
    for (var i = 0; i < terms.length; i++) {
      if (patterns != null) {
        for (final m in patterns![i].allMatches(normText)) {
          out.add((m.start, m.end));
        }
      } else {
        final t = terms[i];
        var from = 0;
        while (true) {
          final idx = normText.indexOf(t, from);
          if (idx < 0) break;
          out.add((idx, idx + t.length));
          from = idx + t.length;
        }
      }
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    // merge overlaps
    final merged = <(int, int)>[];
    for (final r in out) {
      if (merged.isNotEmpty && r.$1 <= merged.last.$2) {
        final last = merged.removeLast();
        merged.add((last.$1, r.$2 > last.$2 ? r.$2 : last.$2));
      } else {
        merged.add(r);
      }
    }
    return merged;
  }
}

class BibleSearchEngine {
  final Bible bible;

  // Flat index, one entry per verse, in canonical order.
  final List<String> _norm = [];
  final List<int> _book = [];
  final List<int> _chapterIdx = [];
  final List<int> _verseIdx = [];

  BibleSearchEngine(this.bible) {
    for (var b = 0; b < bible.books.length; b++) {
      final book = bible.books[b];
      for (var c = 0; c < book.chapters.length; c++) {
        final ch = book.chapters[c];
        for (var v = 0; v < ch.verses.length; v++) {
          _norm.add(normalizeForSearch(ch.verses[v].text));
          _book.add(b);
          _chapterIdx.add(c);
          _verseIdx.add(v);
        }
      }
    }
  }

  int get indexedVerses => _norm.length;

  bool _bookInScope(BibleBook b, BibleSearchQuery q) {
    if (q.bookIds.isNotEmpty) return q.bookIds.contains(b.id);
    switch (q.scope) {
      case BibleSearchScope.all:
        return true;
      case BibleSearchScope.oldTestament:
        return b.testament == Testament.old;
      case BibleSearchScope.newTestament:
        return b.testament == Testament.newT;
      case BibleSearchScope.deuterocanonical:
        return b.isDeutero;
    }
  }

  /// Run [q]. At most [maxHits] verses are returned (all of them when null —
  /// the search screen pages through them); [BibleSearchResults.total] and
  /// the per-book counts always cover every match.
  BibleSearchResults search(BibleSearchQuery q, {int? maxHits}) {
    final matcher = _Matcher(q);
    if (matcher.isEmpty) return BibleSearchResults.empty;

    final inScope = [for (final b in bible.books) _bookInScope(b, q)];
    final singleBook = q.bookIds.length == 1;
    final hits = <BibleSearchHit>[];
    final counts = <String, int>{};
    var total = 0;

    for (var i = 0; i < _norm.length; i++) {
      final bi = _book[i];
      if (!inScope[bi]) continue;
      final book = bible.books[bi];
      final ch = book.chapters[_chapterIdx[i]];
      if (singleBook) {
        if (q.chapterFrom != null && ch.number < q.chapterFrom!) continue;
        if (q.chapterTo != null && ch.number > q.chapterTo!) continue;
      }
      if (!matcher.matches(_norm[i])) continue;
      total++;
      counts[book.id] = (counts[book.id] ?? 0) + 1;
      if (maxHits == null || hits.length < maxHits) {
        final v = ch.verses[_verseIdx[i]];
        hits.add(BibleSearchHit(book.id, ch.number, v.number, v.text));
      }
    }
    return BibleSearchResults(
      hits: hits,
      total: total,
      countsByBook: counts,
      truncated: total > hits.length,
    );
  }

  /// Ranges to highlight in [displayText] (which may be the diacritized
  /// verse or the stripped one) for query [q].
  static List<(int, int)> highlightRanges(String displayText, BibleSearchQuery q) {
    final matcher = _Matcher(q);
    if (matcher.isEmpty) return const [];
    final n = normalizeWithMap(displayText);
    return [
      for (final r in matcher.ranges(n.text))
        mapRangeToSource(n, displayText, r.$1, r.$2),
    ];
  }
}
