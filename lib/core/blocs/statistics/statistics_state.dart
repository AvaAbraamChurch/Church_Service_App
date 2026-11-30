import 'package:church/core/models/family_option.dart';
import 'package:church/core/statistics/statistics_calculator.dart';

export 'package:church/core/models/family_option.dart';
export 'package:church/core/statistics/statistics_calculator.dart'
    show MonthStats;

class StatisticsState {
  final bool loading;
  final List<FamilyOption> families;
  final FamilyOption? selected;
  final int year;
  final int month;

  /// Months from the family's earliest attendance record to the current
  /// month, newest first.
  final List<(int, int)> availableMonths;
  final MonthStats? stats;
  final String? error;

  /// Whether the month after [year]/[month] is not in the future.
  final bool canGoNext;

  /// Priest only: `'CH'` (children) or `'SV'` (servants).
  final String userType;

  const StatisticsState({
    this.loading = false,
    this.families = const [],
    this.selected,
    this.year = 0,
    this.month = 0,
    this.availableMonths = const [],
    this.stats,
    this.error,
    this.canGoNext = false,
    this.userType = 'CH',
  });

  /// Whether the month before [year]/[month] is within [availableMonths]
  /// (bounded at the family's earliest attendance month).
  bool get canGoPrev =>
      availableMonths.isNotEmpty &&
      year * 12 + month >
          availableMonths.last.$1 * 12 + availableMonths.last.$2;

  StatisticsState copyWith({
    bool? loading,
    List<FamilyOption>? families,
    FamilyOption? selected,
    int? year,
    int? month,
    List<(int, int)>? availableMonths,
    MonthStats? stats,
    bool clearStats = false,
    String? error,
    bool clearError = false,
    bool? canGoNext,
    String? userType,
  }) => StatisticsState(
    loading: loading ?? this.loading,
    families: families ?? this.families,
    selected: selected ?? this.selected,
    year: year ?? this.year,
    month: month ?? this.month,
    availableMonths: availableMonths ?? this.availableMonths,
    stats: clearStats ? null : (stats ?? this.stats),
    error: clearError ? null : (error ?? this.error),
    canGoNext: canGoNext ?? this.canGoNext,
    userType: userType ?? this.userType,
  );
}
