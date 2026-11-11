/// Parses Arabic Bible references typed by users into a [BiblePassage].
///
/// Accepted forms (Arabic-Indic or Latin digits, with or without spaces):
///   يو 3: 16          يوحنا ٣ : ١٦          إنجيل يوحنا 3:16
///   يو 3: 16-18       (verse range)
///   يو 3: 16 - 4: 2   (cross-chapter range)
///   مز 23             (whole chapter)       مز 1-3  (chapter range)
///   1 كو 13: 4-7      1كو 13 4             كورنثوس الأولى 13
///   يه 3              (one-chapter book → verse 3)
///   يوحنا             (book only)
///
/// Pure Dart — no Flutter imports.
library;

import '../../models/bible/bible_book_info.dart';
import '../../models/bible/bible_models.dart';
import 'arabic_text.dart';

class BibleReferenceResult {
  final BibleBookInfo book;

  /// null when only a book name was typed.
  final BiblePassage? passage;

  /// Arabic error message when the book was recognized but the
  /// chapter/verse does not exist (e.g. "يو 30").
  final String? error;

  const BibleReferenceResult(this.book, {this.passage, this.error});

  bool get isBookOnly => passage == null && error == null;
  bool get isValid => error == null;
}

class BibleReferenceParser {
  BibleReferenceParser._();

  static const _fillers = {
    'سفر', 'انجيل', 'رساله', 'الرساله', 'بولس', 'الرسول', 'الي', 'اهل',
    'القديس', 'معلمنا', 'مار', 'لمعلمنا',
  };

  static const _ordinals = {
    'اولي': 1, 'الاولي': 1, 'اول': 1, 'الاول': 1,
    'ثانيه': 2, 'الثانيه': 2, 'ثاني': 2, 'الثاني': 2,
    'ثالثه': 3, 'الثالثه': 3, 'ثالث': 3, 'الثالث': 3,
  };

  /// Canonical lookup key for a book name/abbreviation:
  /// "رسالة يوحنا الرسول الأولى" → "1يوحنا", "1 كو" → "1كو".
  static String bookKey(String raw) {
    // Keep ؤ/ئ distinguishable from و/ي so "رؤ" (Revelation) ≠ "رو" (Romans).
    final protected = raw.replaceAll('ؤ', 'ءو').replaceAll('ئ', 'ءي');
    final tokens = normalizeForSearch(protected).split(' ');
    int? number;
    final parts = <String>[];
    for (var t in tokens) {
      if (t.isEmpty) continue;
      final lead = RegExp(r'^([1-3])(\D.*)$').firstMatch(t);
      if (lead != null) {
        number = int.parse(lead.group(1)!);
        t = lead.group(2)!;
      }
      if (RegExp(r'^[1-3]$').hasMatch(t)) {
        number = int.parse(t);
        continue;
      }
      if (_ordinals.containsKey(t)) {
        number = _ordinals[t];
        continue;
      }
      if (_fillers.contains(t)) continue;
      if (t.startsWith('ال') && t.length > 3) t = t.substring(2);
      parts.add(t);
    }
    return '${number ?? ''}${parts.join()}';
  }

  static final Map<String, BibleBookInfo> _keyIndex = _buildIndex();

  static Map<String, BibleBookInfo> _buildIndex() {
    final m = <String, BibleBookInfo>{};
    // Abbreviations first so they win any (unlikely) clash with long names.
    for (final b in BibleBookInfo.all) {
      m.putIfAbsent(bookKey(b.abbr), () => b);
    }
    for (final b in BibleBookInfo.all) {
      for (final s in [b.name, b.fullName, ...b.aliases]) {
        m.putIfAbsent(bookKey(s), () => b);
      }
    }
    return m;
  }

  /// Resolve a typed book name. Exact key match first, then a unique prefix
  /// match ("يوح" → يوحنا, "تكو" → التكوين).
  static BibleBookInfo? resolveBook(String raw) {
    final key = bookKey(raw);
    if (key.isEmpty) return null;
    final exact = _keyIndex[key];
    if (exact != null) return exact;
    final letters = key.replaceAll(RegExp(r'^\d'), '');
    if (letters.length < 2) return null;
    BibleBookInfo? found;
    for (final e in _keyIndex.entries) {
      if (e.key.startsWith(key)) {
        if (found != null && found.id != e.value.id) return null; // ambiguous
        found = e.value;
      }
    }
    return found;
  }

  static final RegExp _refPattern = RegExp(
    r'^\s*([1-3])?\s*([^\d:\-]*[\u0621-\u064A][^\d:\-]*?)\s*(\d+)'
    r'(?:\s*[:.]\s*(\d+)|\s+(\d+))?'
    r'(?:\s*-\s*(\d+)(?:\s*[:.]\s*(\d+))?)?\s*$',
  );

  static final RegExp _bookOnlyPattern =
      RegExp(r'^\s*([1-3])?\s*([^\d:\-]*[\u0621-\u064A][^\d:\-]*)\s*$');

  /// Convert Arabic-Indic digits and dash/colon variants to ASCII.
  static String _prep(String s) {
    final b = StringBuffer();
    for (final c in s.runes) {
      if (c >= 0x0660 && c <= 0x0669) {
        b.writeCharCode(0x30 + c - 0x0660);
      } else if (c >= 0x06F0 && c <= 0x06F9) {
        b.writeCharCode(0x30 + c - 0x06F0);
      } else if (c == 0x2013 || c == 0x2014 || c == 0x2212) {
        b.write('-');
      } else if (c == 0xFF1A) {
        b.write(':');
      } else {
        b.writeCharCode(c);
      }
    }
    return b.toString();
  }

  /// Parse [input]. Returns null when the input is not a reference (so the
  /// caller should treat it as a word search). When [bible] is given the
  /// passage is validated against the real chapter/verse counts.
  static BibleReferenceResult? parse(String input, {Bible? bible}) {
    final s = _prep(input).trim();
    if (s.isEmpty) return null;

    final m = _refPattern.firstMatch(s);
    if (m == null) {
      final b = _bookOnlyPattern.firstMatch(s);
      if (b == null) return null;
      final book = resolveBook('${b.group(1) ?? ''} ${b.group(2)}');
      return book == null ? null : BibleReferenceResult(book);
    }

    final book = resolveBook('${m.group(1) ?? ''} ${m.group(2)}');
    if (book == null) return null;

    var chapter = int.parse(m.group(3)!);
    int? verse = int.tryParse(m.group(4) ?? m.group(5) ?? '');
    final n2 = int.tryParse(m.group(6) ?? '');
    final n3 = int.tryParse(m.group(7) ?? '');

    int? endChapter;
    int? verseEnd;
    if (verse == null) {
      if (n2 != null && n3 != null) {
        return BibleReferenceResult(book, error: 'صيغة الشاهد غير صحيحة');
      }
      endChapter = n2; // chapter range or null
    } else if (n3 != null) {
      endChapter = n2;
      verseEnd = n3;
    } else {
      verseEnd = n2;
    }

    final bBook = bible?.book(book.id);

    // One-chapter books: "يه 3" means Jude 1:3.
    if (bBook != null &&
        bBook.chapters.length == 1 &&
        verse == null &&
        endChapter == null &&
        bBook.chapter(chapter) == null) {
      verse = chapter;
      chapter = bBook.chapters.first.number;
    }

    var passage = BiblePassage(
      bookId: book.id,
      chapter: chapter,
      verseStart: verse,
      endChapter: (endChapter != null && endChapter != chapter) ? endChapter : null,
      verseEnd: (verseEnd != null && endChapter == null && verseEnd == verse)
          ? null
          : verseEnd,
    );

    if (bBook != null) {
      final err = _validate(bBook, passage);
      if (err != null) return BibleReferenceResult(book, error: err);
      passage = _clamp(bBook, passage);
    }
    return BibleReferenceResult(book, passage: passage);
  }

  static String? _validate(BibleBook book, BiblePassage p) {
    final c = book.chapter(p.chapter);
    if (c == null) {
      final nums = book.chapters.map((c) => c.number);
      final first = nums.first, last = nums.last;
      return '${book.name}: لا يوجد أصحاح ${toArabicDigits(p.chapter)} '
          '(الأصحاحات من ${toArabicDigits(first)} إلى ${toArabicDigits(last)})';
    }
    if (p.endChapter != null) {
      if (p.endChapter! < p.chapter || book.chapter(p.endChapter!) == null) {
        return '${book.name}: نطاق الأصحاحات غير صحيح';
      }
    }
    if (p.verseStart != null && c.verse(p.verseStart!) == null) {
      return '${book.name} ${toArabicDigits(p.chapter)}: '
          'لا توجد آية ${toArabicDigits(p.verseStart!)} '
          '(عدد الآيات ${toArabicDigits(c.lastVerse)})';
    }
    if (p.endChapter == null &&
        p.verseStart != null &&
        p.verseEnd != null &&
        p.verseEnd! < p.verseStart!) {
      return 'نهاية النطاق قبل بدايته';
    }
    return null;
  }

  /// Clamp an over-long verse range to the end of its chapter
  /// ("يو 3: 16-99" → 16-36).
  static BiblePassage _clamp(BibleBook book, BiblePassage p) {
    final lastCh = book.chapter(p.lastChapter);
    if (p.verseEnd == null || lastCh == null) return p;
    if (p.verseEnd! <= lastCh.lastVerse) return p;
    return BiblePassage(
      bookId: p.bookId,
      chapter: p.chapter,
      verseStart: p.verseStart,
      endChapter: p.endChapter,
      verseEnd: lastCh.lastVerse,
    );
  }
}
