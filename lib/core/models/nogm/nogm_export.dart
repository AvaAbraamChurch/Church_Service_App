import 'nogm_leaderboard.dart';
import 'nogm_models.dart';

/// Quotes a CSV cell (commas, quotes and line breaks) and neutralises
/// spreadsheet formulas so a child's name can never run as one.
String csvCell(Object? v) {
  var s = (v ?? '').toString();
  if (RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
  if (s.contains(RegExp(r'[",\r\n]'))) s = '"${s.replaceAll('"', '""')}"';
  return s;
}

/// End-of-season sheet: one line per child, ready to review before the
/// coupon payout. Starts with a UTF-8 BOM so Excel reads Arabic correctly.
String buildSeasonCsv(
  NogmSeason season,
  List<NogmRankRow> rows,
  Map<String, NogmProgress> progress,
) {
  const header = [
    'الترتيب',
    'الاسم',
    'الفصل',
    'النجوم',
    'وصل للنجمة',
    'كوبونات مستحقة',
    'اتصرفت',
  ];
  final out = StringBuffer('﻿')..writeln(header.map(csvCell).join(','));
  for (final r in rows) {
    final p = progress[r.child.id];
    out.writeln(
      [
        r.rank,
        r.child.fullName,
        r.child.userClass,
        r.stars,
        r.starReached ? 'نعم' : 'لا',
        p?.pendingCoupons ?? 0,
        (p?.couponsPaid ?? false) ? 'نعم' : 'لا',
      ].map(csvCell).join(','),
    );
  }
  return out.toString();
}
