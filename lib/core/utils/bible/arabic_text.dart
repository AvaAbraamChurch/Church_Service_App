/// Arabic text helpers for the Bible module: diacritic stripping, search
/// normalization (with an index map back to the original text, so matches can
/// be highlighted on the diacritized verse), and digit conversion.
///
/// Pure Dart — no Flutter imports — so it can be unit-tested with `dart test`.
library;

/// Tashkeel (harakat), superscript alef and tatweel.
final RegExp _diacritics = RegExp('[ً-ْٰـ]');

bool _isDiacritic(int c) =>
    (c >= 0x064B && c <= 0x0652) || c == 0x0670 || c == 0x0640;

/// Arabic letters block used for word-boundary checks.
bool isArabicLetter(int c) => (c >= 0x0621 && c <= 0x064A) || c == 0x0671;

/// Remove tashkeel/tatweel only (keeps letters exactly as written).
String stripDiacritics(String s) => s.replaceAll(_diacritics, '');

/// Fold one code unit to its search form. Returns -1 to drop the char,
/// 0x20 for a separator (punctuation/space).
int _fold(int c) {
  if (_isDiacritic(c)) return -1;
  switch (c) {
    case 0x0623: // أ
    case 0x0625: // إ
    case 0x0622: // آ
    case 0x0671: // ٱ
      return 0x0627; // ا
    case 0x0649: // ى
    case 0x0626: // ئ
      return 0x064A; // ي
    case 0x0629: // ة
      return 0x0647; // ه
    case 0x0624: // ؤ
      return 0x0648; // و
  }
  // Arabic-Indic and Persian digits → ASCII
  if (c >= 0x0660 && c <= 0x0669) return 0x30 + (c - 0x0660);
  if (c >= 0x06F0 && c <= 0x06F9) return 0x30 + (c - 0x06F0);
  // Latin letters → lower case
  if (c >= 0x41 && c <= 0x5A) return c + 32;
  final isLetterOrDigit = isArabicLetter(c) ||
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x61 && c <= 0x7A);
  return isLetterOrDigit ? c : 0x20;
}

/// Normalized text plus, for every normalized char, the index of the
/// original char it came from.
class NormalizedText {
  final String text;
  final List<int> sourceIndex;
  const NormalizedText(this.text, this.sourceIndex);
}

/// Normalize for searching: drop diacritics, unify alef/ya/ta-marbuta/hamza
/// carriers, turn punctuation into single spaces, trim.
NormalizedText normalizeWithMap(String input) {
  final out = StringBuffer();
  final map = <int>[];
  var lastWasSpace = true; // trims leading spaces
  for (var i = 0; i < input.length; i++) {
    final f = _fold(input.codeUnitAt(i));
    if (f < 0) continue;
    if (f == 0x20) {
      if (lastWasSpace) continue;
      lastWasSpace = true;
    } else {
      lastWasSpace = false;
    }
    out.writeCharCode(f);
    map.add(i);
  }
  var s = out.toString();
  if (s.endsWith(' ')) {
    s = s.substring(0, s.length - 1);
    map.removeLast();
  }
  return NormalizedText(s, map);
}

/// Normalized search form without the index map.
String normalizeForSearch(String input) => normalizeWithMap(input).text;

/// Convert a normalized-text range [start, end) back to a range in the
/// original text, extending the end over any trailing diacritics so the
/// highlight covers the tashkeel of the last letter.
(int, int) mapRangeToSource(
    NormalizedText n, String original, int start, int end) {
  final s = n.sourceIndex[start];
  var e = n.sourceIndex[end - 1] + 1;
  while (e < original.length && _isDiacritic(original.codeUnitAt(e))) {
    e++;
  }
  return (s, e);
}

const _arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

/// 123 → ١٢٣
String toArabicDigits(Object n) {
  final s = n.toString();
  final b = StringBuffer();
  for (final ch in s.codeUnits) {
    if (ch >= 0x30 && ch <= 0x39) {
      b.write(_arabicDigits[ch - 0x30]);
    } else {
      b.writeCharCode(ch);
    }
  }
  return b.toString();
}
