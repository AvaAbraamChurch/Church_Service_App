/// Groups the 75 books (Coptic Orthodox order, as in the asset) into the
/// sections shown on the Bible home: «أسفار الشريعة (التوراة)» and so on.
library;

class BibleSection {
  final String title;
  final List<String> bookIds;
  const BibleSection(this.title, this.bookIds);
}

const List<BibleSection> oldTestamentSections = [
  BibleSection('أسفار الشريعة (التوراة)', ['GEN', 'EXO', 'LEV', 'NUM', 'DEU']),
  BibleSection('الأسفار التاريخية', [
    'JOS',
    'JDG',
    'RUT',
    '1SA',
    '2SA',
    '1KI',
    '2KI',
    '1CH',
    '2CH',
    'EZR',
    'NEH',
    'TOB',
    'JDT',
    'EST',
    'ESA',
    '1MA',
    '2MA',
  ]),
  BibleSection('الأسفار الشعرية والحكمة', [
    'JOB',
    'PSA',
    'PRO',
    'ECC',
    'SNG',
    'WIS',
    'SIR',
  ]),
  BibleSection('الأسفار النبوية (الكبار)', [
    'ISA',
    'JER',
    'LAM',
    'BAR',
    'EZK',
    'DAN',
    'DNA',
  ]),
  BibleSection('الأسفار النبوية (الصغار)', [
    'HOS',
    'JOL',
    'AMO',
    'OBA',
    'JON',
    'MIC',
    'NAM',
    'HAB',
    'ZEP',
    'HAG',
    'ZEC',
    'MAL',
  ]),
];

const List<BibleSection> newTestamentSections = [
  BibleSection('الأناجيل الأربعة', ['MAT', 'MRK', 'LUK', 'JHN']),
  BibleSection('سفر أعمال الرسل', ['ACT']),
  BibleSection('رسائل معلمنا بولس', [
    'ROM',
    '1CO',
    '2CO',
    'GAL',
    'EPH',
    'PHP',
    'COL',
    '1TH',
    '2TH',
    '1TI',
    '2TI',
    'TIT',
    'PHM',
    'HEB',
  ]),
  BibleSection('الرسائل الجامعة', [
    'JAS',
    '1PE',
    '2PE',
    '1JN',
    '2JN',
    '3JN',
    'JUD',
  ]),
  BibleSection('سفر الرؤيا', ['REV']),
];

/// Every id from [ids] that no section lists, kept in order (so a book added
/// to the asset later still shows up, under «أسفار أخرى»).
List<String> unsectioned(Iterable<String> ids, List<BibleSection> sections) {
  final known = {for (final s in sections) ...s.bookIds};
  return [
    for (final id in ids)
      if (!known.contains(id)) id,
  ];
}
