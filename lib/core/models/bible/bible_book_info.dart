/// Static metadata for every book in the St-Takla Arabic Bible asset:
/// display names, common Arabic abbreviations and aliases (used by the
/// reference parser), testament, and whether the book is deuterocanonical.
///
/// Order matches the asset (Coptic Orthodox ordering, deuterocanonical books
/// placed in the Old Testament as on St-Takla.org).
///
/// Pure Dart — no Flutter imports.
library;

import 'bible_models.dart' show Testament;

class BibleBookInfo {
  /// USFM-style id (GEN, EXO, … JHN, … REV). ESA = additions to Esther,
  /// DNA = additions to Daniel.
  final String id;

  /// Short display name: "التكوين", "يوحنا", "كورنثوس الأولى".
  final String name;

  /// Full title: "سفر التكوين", "إنجيل يوحنا", …
  final String fullName;

  /// Standard abbreviation: "تك", "يو", "1كو".
  final String abbr;

  /// Extra spellings people type (all normalized at lookup time).
  final List<String> aliases;
  final Testament testament;
  final bool deutero;

  const BibleBookInfo(
    this.id,
    this.name,
    this.fullName,
    this.abbr,
    this.testament, {
    this.aliases = const [],
    this.deutero = false,
  });

  static BibleBookInfo? byId(String id) => _byId[id];

  static final Map<String, BibleBookInfo> _byId = {
    for (final b in all) b.id: b,
  };

  static const _o = Testament.old;
  static const _n = Testament.newT;

  static const List<BibleBookInfo> all = [
    BibleBookInfo('GEN', 'التكوين', 'سفر التكوين', 'تك', _o),
    BibleBookInfo('EXO', 'الخروج', 'سفر الخروج', 'خر', _o),
    BibleBookInfo('LEV', 'اللاويين', 'سفر اللاويين', 'لا', _o),
    BibleBookInfo('NUM', 'العدد', 'سفر العدد', 'عد', _o),
    BibleBookInfo('DEU', 'التثنية', 'سفر التثنية', 'تث', _o),
    BibleBookInfo('JOS', 'يشوع', 'سفر يشوع', 'يش', _o),
    BibleBookInfo('JDG', 'القضاة', 'سفر القضاة', 'قض', _o),
    BibleBookInfo('RUT', 'راعوث', 'سفر راعوث', 'را', _o),
    BibleBookInfo('1SA', 'صموئيل الأول', 'سفر صموئيل الأول', '1صم', _o),
    BibleBookInfo('2SA', 'صموئيل الثاني', 'سفر صموئيل الثاني', '2صم', _o),
    BibleBookInfo('1KI', 'الملوك الأول', 'سفر الملوك الأول', '1مل', _o),
    BibleBookInfo('2KI', 'الملوك الثاني', 'سفر الملوك الثاني', '2مل', _o),
    BibleBookInfo('1CH', 'أخبار الأيام الأول', 'سفر أخبار الأيام الأول', '1أخ', _o,
        aliases: ['أخبار الأول', '1 أيام']),
    BibleBookInfo('2CH', 'أخبار الأيام الثاني', 'سفر أخبار الأيام الثاني', '2أخ', _o,
        aliases: ['أخبار الثاني', '2 أيام']),
    BibleBookInfo('EZR', 'عزرا', 'سفر عزرا', 'عز', _o),
    BibleBookInfo('NEH', 'نحميا', 'سفر نحميا', 'نح', _o),
    BibleBookInfo('TOB', 'طوبيا', 'سفر طوبيا', 'طو', _o, deutero: true),
    BibleBookInfo('JDT', 'يهوديت', 'سفر يهوديت', 'يهو', _o, deutero: true),
    BibleBookInfo('EST', 'أستير', 'سفر أستير', 'أس', _o, aliases: ['استير']),
    BibleBookInfo('ESA', 'تتمة أستير', 'تتمة سفر أستير', 'تتمة أس', _o,
        deutero: true, aliases: ['تتمة سفر أستير']),
    BibleBookInfo('JOB', 'أيوب', 'سفر أيوب', 'أي', _o),
    BibleBookInfo('PSA', 'المزامير', 'سفر المزامير', 'مز', _o,
        aliases: ['مزمور', 'المزمور', 'مزامير']),
    BibleBookInfo('PRO', 'الأمثال', 'سفر الأمثال', 'أم', _o),
    BibleBookInfo('ECC', 'الجامعة', 'سفر الجامعة', 'جا', _o),
    BibleBookInfo('SNG', 'نشيد الأنشاد', 'سفر نشيد الأنشاد', 'نش', _o,
        aliases: ['نشيد', 'النشيد']),
    BibleBookInfo('WIS', 'الحكمة', 'سفر الحكمة', 'حك', _o, deutero: true),
    BibleBookInfo('SIR', 'يشوع بن سيراخ', 'سفر يشوع بن سيراخ', 'سي', _o,
        deutero: true, aliases: ['سيراخ', 'ابن سيراخ', 'يشوع ابن سيراخ']),
    BibleBookInfo('ISA', 'إشعياء', 'سفر إشعياء', 'إش', _o, aliases: ['اشعيا']),
    BibleBookInfo('JER', 'إرميا', 'سفر إرميا', 'إر', _o, aliases: ['ارمياء']),
    BibleBookInfo('LAM', 'مراثي إرميا', 'سفر مراثي إرميا', 'مرا', _o,
        aliases: ['مراثي']),
    BibleBookInfo('BAR', 'باروخ', 'سفر باروخ', 'با', _o, deutero: true),
    BibleBookInfo('EZK', 'حزقيال', 'سفر حزقيال', 'حز', _o, aliases: ['حزقيئيل']),
    BibleBookInfo('DAN', 'دانيال', 'سفر دانيال', 'دا', _o, aliases: ['دانيآل']),
    BibleBookInfo('DNA', 'تتمة دانيال', 'تتمة سفر دانيال', 'تتمة دا', _o,
        deutero: true, aliases: ['تتمة سفر دانيال']),
    BibleBookInfo('HOS', 'هوشع', 'سفر هوشع', 'هو', _o),
    BibleBookInfo('JOL', 'يوئيل', 'سفر يوئيل', 'يوء', _o),
    BibleBookInfo('AMO', 'عاموس', 'سفر عاموس', 'عا', _o),
    BibleBookInfo('OBA', 'عوبديا', 'سفر عوبديا', 'عو', _o),
    BibleBookInfo('JON', 'يونان', 'سفر يونان', 'يون', _o),
    BibleBookInfo('MIC', 'ميخا', 'سفر ميخا', 'مي', _o),
    BibleBookInfo('NAM', 'ناحوم', 'سفر ناحوم', 'نا', _o),
    BibleBookInfo('HAB', 'حبقوق', 'سفر حبقوق', 'حب', _o),
    BibleBookInfo('ZEP', 'صفنيا', 'سفر صفنيا', 'صف', _o),
    BibleBookInfo('HAG', 'حجي', 'سفر حجي', 'حج', _o),
    BibleBookInfo('ZEC', 'زكريا', 'سفر زكريا', 'زك', _o),
    BibleBookInfo('MAL', 'ملاخي', 'سفر ملاخي', 'ملا', _o),
    BibleBookInfo('1MA', 'المكابيين الأول', 'سفر المكابيين الأول', '1مك', _o,
        deutero: true),
    BibleBookInfo('2MA', 'المكابيين الثاني', 'سفر المكابيين الثاني', '2مك', _o,
        deutero: true),
    BibleBookInfo('MAT', 'متى', 'إنجيل متى', 'مت', _n),
    BibleBookInfo('MRK', 'مرقس', 'إنجيل مرقس', 'مر', _n),
    BibleBookInfo('LUK', 'لوقا', 'إنجيل لوقا', 'لو', _n),
    BibleBookInfo('JHN', 'يوحنا', 'إنجيل يوحنا', 'يو', _n),
    BibleBookInfo('ACT', 'أعمال الرسل', 'سفر أعمال الرسل', 'أع', _n,
        aliases: ['أعمال', 'الأعمال']),
    BibleBookInfo('ROM', 'رومية', 'رسالة بولس الرسول إلى أهل رومية', 'رو', _n),
    BibleBookInfo('1CO', 'كورنثوس الأولى',
        'رسالة بولس الرسول الأولى إلى أهل كورنثوس', '1كو', _n),
    BibleBookInfo('2CO', 'كورنثوس الثانية',
        'رسالة بولس الرسول الثانية إلى أهل كورنثوس', '2كو', _n),
    BibleBookInfo('GAL', 'غلاطية', 'رسالة بولس الرسول إلى أهل غلاطية', 'غل', _n),
    BibleBookInfo('EPH', 'أفسس', 'رسالة بولس الرسول إلى أهل أفسس', 'أف', _n),
    BibleBookInfo('PHP', 'فيلبي', 'رسالة بولس الرسول إلى أهل فيلبي', 'في', _n),
    BibleBookInfo('COL', 'كولوسي', 'رسالة بولس الرسول إلى أهل كولوسي', 'كو', _n),
    BibleBookInfo('1TH', 'تسالونيكي الأولى',
        'رسالة بولس الرسول الأولى إلى أهل تسالونيكي', '1تس', _n),
    BibleBookInfo('2TH', 'تسالونيكي الثانية',
        'رسالة بولس الرسول الثانية إلى أهل تسالونيكي', '2تس', _n),
    BibleBookInfo('1TI', 'تيموثاوس الأولى',
        'رسالة بولس الرسول الأولى إلى تيموثاوس', '1تي', _n),
    BibleBookInfo('2TI', 'تيموثاوس الثانية',
        'رسالة بولس الرسول الثانية إلى تيموثاوس', '2تي', _n),
    BibleBookInfo('TIT', 'تيطس', 'رسالة بولس الرسول إلى تيطس', 'تي', _n),
    BibleBookInfo('PHM', 'فليمون', 'رسالة بولس الرسول إلى فليمون', 'فل', _n),
    BibleBookInfo('HEB', 'العبرانيين', 'الرسالة إلى العبرانيين', 'عب', _n),
    BibleBookInfo('JAS', 'يعقوب', 'رسالة يعقوب', 'يع', _n),
    BibleBookInfo('1PE', 'بطرس الأولى', 'رسالة بطرس الرسول الأولى', '1بط', _n),
    BibleBookInfo('2PE', 'بطرس الثانية', 'رسالة بطرس الرسول الثانية', '2بط', _n),
    BibleBookInfo('1JN', 'يوحنا الأولى', 'رسالة يوحنا الرسول الأولى', '1يو', _n),
    BibleBookInfo('2JN', 'يوحنا الثانية', 'رسالة يوحنا الرسول الثانية', '2يو', _n),
    BibleBookInfo('3JN', 'يوحنا الثالثة', 'رسالة يوحنا الرسول الثالثة', '3يو', _n),
    BibleBookInfo('JUD', 'يهوذا', 'رسالة يهوذا', 'يه', _n),
    BibleBookInfo('REV', 'الرؤيا', 'سفر الرؤيا', 'رؤ', _n,
        aliases: ['رؤيا يوحنا', 'سفر الرؤيا']),
  ];
}
