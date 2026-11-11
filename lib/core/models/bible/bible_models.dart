/// Bible data model: books → chapters → verses.
///
/// Text source: St-Takla.org Arabic Bible (Van Dyck, with diacritics),
/// converted once into `assets/bible/bible_ar_svd.json.gz`
/// (see `tools/bible/README.md`).
///
/// Pure Dart — no Flutter imports.
library;

import 'bible_book_info.dart';

enum Testament { old, newT }

class BibleVerse {
  final int number;
  final String text;
  const BibleVerse(this.number, this.text);
}

class BibleChapter {
  final int number;

  /// Psalm superscription (e.g. "مَزْمُورٌ لِدَاوُدَ"), null for most chapters.
  final String? title;
  final List<BibleVerse> verses;

  const BibleChapter({required this.number, this.title, required this.verses});

  int get firstVerse => verses.isEmpty ? 1 : verses.first.number;
  int get lastVerse => verses.isEmpty ? 0 : verses.last.number;

  BibleVerse? verse(int n) {
    for (final v in verses) {
      if (v.number == n) return v;
    }
    return null;
  }
}

class BibleBook {
  final BibleBookInfo info;

  /// Position in canonical order (0-based), used for sorting results.
  final int order;
  final List<BibleChapter> chapters;

  const BibleBook({
    required this.info,
    required this.order,
    required this.chapters,
  });

  String get id => info.id;
  String get name => info.name;
  Testament get testament => info.testament;
  bool get isDeutero => info.deutero;

  /// Chapter numbers are not always 1..n (e.g. "تتمة دانيال" has 3, 13, 14).
  BibleChapter? chapter(int n) {
    for (final c in chapters) {
      if (c.number == n) return c;
    }
    return null;
  }

  int indexOfChapter(int n) => chapters.indexWhere((c) => c.number == n);
}

class Bible {
  final String source;
  final List<BibleBook> books;
  final Map<String, BibleBook> _byId;

  Bible({required this.source, required this.books})
      : _byId = {for (final b in books) b.id: b};

  BibleBook? book(String id) => _byId[id];

  int get verseCount =>
      books.fold(0, (s, b) => s + b.chapters.fold(0, (t, c) => t + c.verses.length));

  /// Parse the compact JSON produced by `tools/bible/parse_bible.py`:
  /// {"books":[{"id","chapters":[{"n","t"?,"v":[[num,text],..]}]}]}
  factory Bible.fromJson(Map<String, dynamic> json) {
    final books = <BibleBook>[];
    final rawBooks = json['books'] as List;
    for (var i = 0; i < rawBooks.length; i++) {
      final b = rawBooks[i] as Map<String, dynamic>;
      final info = BibleBookInfo.byId(b['id'] as String);
      if (info == null) continue; // unknown id — skip rather than crash
      final chapters = <BibleChapter>[];
      for (final c in b['chapters'] as List) {
        final cm = c as Map<String, dynamic>;
        chapters.add(BibleChapter(
          number: cm['n'] as int,
          title: cm['t'] as String?,
          verses: [
            for (final v in cm['v'] as List)
              BibleVerse((v as List)[0] as int, v[1] as String),
          ],
        ));
      }
      books.add(BibleBook(info: info, order: books.length, chapters: chapters));
    }
    return Bible(source: json['source'] as String? ?? '', books: books);
  }
}

/// A resolved location/passage in the Bible.
class BiblePassage {
  final String bookId;
  final int chapter;

  /// null = whole chapter (or chapter range when [endChapter] is set).
  final int? verseStart;
  final int? endChapter;
  final int? verseEnd;

  const BiblePassage({
    required this.bookId,
    required this.chapter,
    this.verseStart,
    this.endChapter,
    this.verseEnd,
  });

  int get lastChapter => endChapter ?? chapter;
  bool get isWholeChapter => verseStart == null;

  /// Human-readable Arabic reference, e.g. "يوحنا ٣: ١٦-١٨".
  String label({bool arabicDigits = true}) {
    final info = BibleBookInfo.byId(bookId);
    String d(int n) => arabicDigits ? _ad(n) : '$n';
    final b = StringBuffer(info?.name ?? bookId)..write(' ')..write(d(chapter));
    if (verseStart != null) b.write(': ${d(verseStart!)}');
    if (endChapter != null && endChapter != chapter) {
      b.write(' - ${d(endChapter!)}');
      if (verseEnd != null) b.write(': ${d(verseEnd!)}');
    } else if (verseEnd != null && verseEnd != verseStart) {
      b.write('-${d(verseEnd!)}');
    }
    return b.toString();
  }

  Map<String, dynamic> toMap() => {
        'bookId': bookId,
        'chapter': chapter,
        if (verseStart != null) 'verseStart': verseStart,
        if (endChapter != null) 'endChapter': endChapter,
        if (verseEnd != null) 'verseEnd': verseEnd,
      };

  static BiblePassage? fromMap(Map<String, dynamic>? m) {
    if (m == null || m['bookId'] == null || m['chapter'] == null) return null;
    return BiblePassage(
      bookId: m['bookId'] as String,
      chapter: (m['chapter'] as num).toInt(),
      verseStart: (m['verseStart'] as num?)?.toInt(),
      endChapter: (m['endChapter'] as num?)?.toInt(),
      verseEnd: (m['verseEnd'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BiblePassage &&
      other.bookId == bookId &&
      other.chapter == chapter &&
      other.verseStart == verseStart &&
      other.endChapter == endChapter &&
      other.verseEnd == verseEnd;

  @override
  int get hashCode => Object.hash(bookId, chapter, verseStart, endChapter, verseEnd);

  @override
  String toString() => label(arabicDigits: false);
}

String _ad(int n) {
  const d = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return n.toString().split('').map((c) => d[int.parse(c)]).join();
}
