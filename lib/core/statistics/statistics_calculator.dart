import 'package:church/core/constants/strings.dart' as strings;
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/attendance/visit_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/attendance_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

/// Attendance types in display/tie-break order.
const List<String> kStatsAttendanceTypes = [
  strings.holyMass,
  strings.sunday,
  strings.hymns,
  strings.bibleClass,
];

class WeekBar {
  final String label;
  final Map<String, int> presentByType;
  const WeekBar({required this.label, required this.presentByType});
}

class CouponLeader {
  final UserModel child;
  final int net;
  const CouponLeader({required this.child, required this.net});
}

class ChildRow {
  final UserModel child;
  final Map<String, int> presentByType;
  final int visits;
  const ChildRow({
    required this.child,
    required this.presentByType,
    required this.visits,
  });
}

class MonthStats {
  /// Null when the family had no service days (shown as a dash).
  final double? attendanceRate;
  final int childCount;
  final String? mostAttendedType;
  final UserModel? lowestChild;
  final List<WeekBar> weeks;
  final List<UserModel> needsVisit;
  final List<CouponLeader> topCoupons;
  final List<ChildRow> rows;

  const MonthStats({
    required this.attendanceRate,
    required this.childCount,
    required this.mostAttendedType,
    required this.lowestChild,
    required this.weeks,
    required this.needsVisit,
    required this.topCoupons,
    required this.rows,
  });

  bool get isEmpty =>
      attendanceRate == null &&
      topCoupons.isEmpty &&
      rows.every((r) => r.visits == 0);
}

/// KPI label/value pairs shared by the screen and the PDF. [servants] is the
/// priest's الخدام mode.
List<(String, String)> kpiItems(MonthStats stats, {bool servants = false}) {
  final rate = stats.attendanceRate;
  return [
    ('نسبة الحضور', rate == null ? '—' : '${(rate * 100).round()}%'),
    (servants ? 'عدد الخدام' : 'عدد المخدومين', '${stats.childCount}'),
    ('أكثر نوع حضور', stats.mostAttendedType ?? '—'),
    ('أقل حضور', stats.lowestChild?.fullName ?? '—'),
  ];
}

/// Pure computation of the monthly statistics. No I/O.
class StatisticsCalculator {
  static bool _isPresent(AttendanceModel a) =>
      a.status == AttendanceStatus.present || a.status == AttendanceStatus.late;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static MonthStats compute({
    required int year,
    required int month,
    required DateTime today,
    required List<UserModel> children,
    required List<AttendanceModel> attendance,
    required List<VisitModel> visits,
    required List<Map<String, dynamic>> pointsTransactions,
  }) {
    final ids = {for (final c in children) c.id};
    final monthStart = DateTime(year, month, 1);
    final nextMonth = DateTime(year, month + 1, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;

    bool inMonth(DateTime d) =>
        !d.isBefore(monthStart) && d.isBefore(nextMonth);

    final listed = attendance.where((a) => ids.contains(a.userId)).toList();
    // Collapse duplicate records (re-submitted days, offline fallbacks) to one
    // per (child, type, day); a present record wins over an absent one.
    final deduped = <String, AttendanceModel>{};
    for (final a in listed) {
      if (!inMonth(a.date) ||
          !kStatsAttendanceTypes.contains(a.attendanceType)) {
        continue;
      }
      final key =
          '${a.userId}|${a.attendanceType}|${a.date.year}-'
          '${a.date.month}-${a.date.day}';
      final prev = deduped[key];
      if (prev == null || (!_isPresent(prev) && _isPresent(a))) {
        deduped[key] = a;
      }
    }
    final monthRecords = deduped.values.toList();

    // Present counts per child / type, and service days per type.
    final presentByChild = <String, Map<String, int>>{
      for (final c in children)
        c.id: {for (final t in kStatsAttendanceTypes) t: 0},
    };
    final serviceDays = <String, Set<int>>{
      for (final t in kStatsAttendanceTypes) t: <int>{},
    };
    final bucketCount = (daysInMonth / 7).ceil();
    final weekCounts = List.generate(
      bucketCount,
      (_) => {for (final t in kStatsAttendanceTypes) t: 0},
    );
    var presentTotal = 0;
    final presentByType = {for (final t in kStatsAttendanceTypes) t: 0};

    for (final a in monthRecords) {
      final type = a.attendanceType!;
      serviceDays[type]!.add(a.date.day);
      if (!_isPresent(a)) continue;
      presentTotal++;
      presentByType[type] = presentByType[type]! + 1;
      final m = presentByChild[a.userId]!;
      m[type] = m[type]! + 1;
      final b = ((a.date.day - 1) ~/ 7).clamp(0, bucketCount - 1);
      weekCounts[b][type] = weekCounts[b][type]! + 1;
    }

    final totalServiceDays = serviceDays.values.fold<int>(
      0,
      (s, d) => s + d.length,
    );
    final denominator = children.length * totalServiceDays;
    final double? rate = denominator == 0 ? null : presentTotal / denominator;

    String? mostType;
    if (presentTotal > 0) {
      var best = -1;
      for (final t in kStatsAttendanceTypes) {
        if (presentByType[t]! > best) {
          best = presentByType[t]!;
          mostType = t;
        }
      }
    }

    int totalOf(UserModel c) =>
        presentByChild[c.id]!.values.fold<int>(0, (s, v) => s + v);

    UserModel? lowest;
    for (final c in children) {
      if (lowest == null) {
        lowest = c;
        continue;
      }
      final cmp = totalOf(c).compareTo(totalOf(lowest));
      if (cmp < 0 || (cmp == 0 && c.fullName.compareTo(lowest.fullName) < 0)) {
        lowest = c;
      }
    }

    final weeks = [
      for (var i = 0; i < bucketCount; i++)
        WeekBar(label: 'أسبوع ${i + 1}', presentByType: weekCounts[i]),
    ];

    // Needs visit: 21 days ending at min(today, month end).
    final monthEnd = DateTime(year, month, daysInMonth);
    final todayDay = _day(today);
    final windowEnd = todayDay.isBefore(monthEnd) ? todayDay : monthEnd;
    // Calendar-day arithmetic (not Duration) so a DST change cannot shift it.
    final windowStart = DateTime(
      windowEnd.year,
      windowEnd.month,
      windowEnd.day - 20,
    );
    final windowEndExcl = DateTime(
      windowEnd.year,
      windowEnd.month,
      windowEnd.day + 1,
    );
    final windowRecords = listed
        .where(
          (a) =>
              kStatsAttendanceTypes.contains(a.attendanceType) &&
              !a.date.isBefore(windowStart) &&
              a.date.isBefore(windowEndExcl),
        )
        .toList();
    final needsVisit = <UserModel>[];
    if (windowRecords.isNotEmpty) {
      final presentIds = windowRecords
          .where(_isPresent)
          .map((a) => a.userId)
          .toSet();
      needsVisit.addAll(children.where((c) => !presentIds.contains(c.id)));
    }

    // Coupons.
    final net = <String, int>{};
    for (final t in pointsTransactions) {
      final uid = t['userId']?.toString();
      if (uid == null || !ids.contains(uid)) continue;
      final ts = t['createdAt'];
      final DateTime? when = ts is Timestamp
          ? ts.toDate()
          : (ts is DateTime ? ts : null);
      if (when == null || !inMonth(when)) continue;
      final p = t['points'];
      final pts = p is num ? p.toInt() : 0;
      if (t['type'] == 'MANUAL_ADDITION') {
        net[uid] = (net[uid] ?? 0) + pts.abs();
      } else if (t['type'] == 'MANUAL_DEDUCTION') {
        net[uid] = (net[uid] ?? 0) - pts.abs();
      }
    }
    final leaders =
        [
          for (final c in children)
            if ((net[c.id] ?? 0) > 0) CouponLeader(child: c, net: net[c.id]!),
        ]..sort((a, b) {
          final n = b.net.compareTo(a.net);
          return n != 0 ? n : a.child.fullName.compareTo(b.child.fullName);
        });

    // Visits per child in month.
    final visitCount = <String, int>{};
    for (final v in visits) {
      if (!ids.contains(v.childId) || !inMonth(v.date)) continue;
      visitCount[v.childId] = (visitCount[v.childId] ?? 0) + 1;
    }

    final rows = [
      for (final c in children)
        ChildRow(
          child: c,
          presentByType: presentByChild[c.id]!,
          visits: visitCount[c.id] ?? 0,
        ),
    ];

    return MonthStats(
      attendanceRate: rate,
      childCount: children.length,
      mostAttendedType: mostType,
      lowestChild: lowest,
      weeks: weeks,
      needsVisit: needsVisit,
      topCoupons: leaders.take(5).toList(),
      rows: rows,
    );
  }
}
