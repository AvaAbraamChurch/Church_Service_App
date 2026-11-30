import 'package:church/core/constants/strings.dart' as strings;
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/attendance_enum.dart';

/// How long a child has been away: 2 weeks, or 3 weeks and more.
enum AbsenceLevel { two, three }

/// A child who hasn't attended for 14+ days.
class ChildAbsence {
  final UserModel child;
  final AbsenceLevel level;

  /// Calendar date of the last attendance in the lookback window, or null.
  final DateTime? lastAttended;

  /// Whole days since [lastAttended] (or since the lookback start).
  final int days;

  const ChildAbsence({
    required this.child,
    required this.level,
    required this.lastAttended,
    required this.days,
  });

  int get weeks => days ~/ 7;
}

const int kAbsenceLookbackDays = 35;
const int kAbsenceTwoWeeks = 14;
const int kAbsenceThreeWeeks = 21;

/// Attendance types that are a visit to the child, not the child attending.
const Set<String> kVisitAttendanceTypes = {
  'visit',
  strings.visit,
  strings.homeVisit,
  'افتقاد',
};

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

int _daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// The family's children absent 14+ days on [today], 'three' first then by
/// name. Same rule as supabase/functions/absence-alerts/absence.ts:
/// attended = present/late in any service except visits; a family with no
/// (non-visit) record in the last 14 days gives an empty list; inactive
/// children and accounts newer than 14 days are left out.
List<ChildAbsence> absencesFor(
  List<UserModel> children,
  List<AttendanceModel> attendance,
  DateTime today,
) {
  final day = _day(today);
  final kids = {
    for (final c in children)
      if (c.isActive &&
          (c.createdAt == null ||
              _daysBetween(c.createdAt!, day) >= kAbsenceTwoWeeks))
        c.id: c,
  };

  final last = <String, DateTime>{};
  var familyActive = false;
  for (final a in attendance) {
    if (kVisitAttendanceTypes.contains(a.attendanceType)) continue;
    if (!kids.containsKey(a.userId)) continue;
    final age = _daysBetween(a.date, day);
    if (age < 0 || age > kAbsenceLookbackDays) continue;
    if (age < kAbsenceTwoWeeks) familyActive = true;
    if (a.status != AttendanceStatus.present &&
        a.status != AttendanceStatus.late) {
      continue;
    }
    final d = _day(a.date);
    final prev = last[a.userId];
    if (prev == null || d.isAfter(prev)) last[a.userId] = d;
  }
  if (!familyActive) return const [];

  final out = <ChildAbsence>[];
  for (final c in kids.values) {
    final seen = last[c.id];
    final days = seen == null ? kAbsenceLookbackDays : _daysBetween(seen, day);
    if (seen != null && days < kAbsenceTwoWeeks) continue;
    out.add(ChildAbsence(
      child: c,
      level: seen == null || days >= kAbsenceThreeWeeks
          ? AbsenceLevel.three
          : AbsenceLevel.two,
      lastAttended: seen,
      days: days,
    ));
  }
  out.sort((a, b) {
    if (a.level != b.level) return a.level == AbsenceLevel.three ? -1 : 1;
    return a.child.fullName.compareTo(b.child.fullName);
  });
  return out;
}
