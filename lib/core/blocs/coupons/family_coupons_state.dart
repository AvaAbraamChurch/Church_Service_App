import 'package:church/core/models/family_option.dart';
export 'package:church/core/models/family_option.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/core/utils/bible/arabic_text.dart';

/// A child with the current balance and this week's net manual coupons.
class ChildCoupons {
  final UserModel child;
  final int balance;
  final int weeklyGiven;
  const ChildCoupons({
    required this.child,
    required this.balance,
    required this.weeklyGiven,
  });

  int get weeklyRemaining {
    final r = CouponPointsService.weeklyManualCouponCap - weeklyGiven;
    return r < 0 ? 0 : r;
  }
}

class CouponHistoryEntry {
  final DateTime createdAt;
  final int points;
  final String reason;
  final String adjustedByName;
  const CouponHistoryEntry({
    required this.createdAt,
    required this.points,
    required this.reason,
    required this.adjustedByName,
  });
}

/// Outcome of an add/deduct request over one or many children.
class AdjustResult {
  final int ok;
  final int capped;
  final int insufficient;
  final int failed;

  /// Subset of [failed] whose reason was `not_found`.
  final int notFound;
  final bool queuedOffline;

  /// True when the request was ignored because another one was running.
  final bool busy;
  const AdjustResult({
    this.ok = 0,
    this.capped = 0,
    this.insufficient = 0,
    this.failed = 0,
    this.notFound = 0,
    this.queuedOffline = false,
    this.busy = false,
  });

  /// Insufficient balance, not-found, permission and other errors are all
  /// reported as "فشلوا".
  String get message {
    final fail = insufficient + failed;
    final b = StringBuffer('تم لـ $ok');
    if (capped > 0) b.write('، و$capped وصلوا للحد الأسبوعي');
    if (fail > 0) b.write('، و$fail فشلوا');
    return b.toString();
  }
}

class FamilyCouponsState {
  final bool loading;
  final List<FamilyOption> families;
  final FamilyOption? selected;
  final List<ChildCoupons> children;
  final String query;
  final Set<String> selectedIds;
  final bool selecting;
  final String? error;
  final bool offline;

  /// An add/deduct request is running; the screen blocks further input.
  final bool adjusting;

  /// This week's totals could not be read; weekly fields show 0.
  final bool weeklyUnavailable;

  const FamilyCouponsState({
    this.loading = false,
    this.families = const [],
    this.selected,
    this.children = const [],
    this.query = '',
    this.selectedIds = const {},
    this.selecting = false,
    this.error,
    this.offline = false,
    this.adjusting = false,
    this.weeklyUnavailable = false,
  });

  int get totalCoupons => children.fold(0, (s, c) => s + c.balance);
  int get childCount => children.length;
  int get weeklyDistributed => children.fold(0, (s, c) => s + c.weeklyGiven);

  /// Children whose name contains [query] (case and diacritics insensitive).
  List<ChildCoupons> get visible {
    final q = normalizeForSearch(query);
    if (q.isEmpty) return children;
    return children
        .where((c) => normalizeForSearch(c.child.fullName).contains(q))
        .toList();
  }

  FamilyCouponsState copyWith({
    bool? loading,
    List<FamilyOption>? families,
    FamilyOption? selected,
    List<ChildCoupons>? children,
    String? query,
    Set<String>? selectedIds,
    bool? selecting,
    String? error,
    bool clearError = false,
    bool? offline,
    bool? adjusting,
    bool? weeklyUnavailable,
  }) => FamilyCouponsState(
    loading: loading ?? this.loading,
    families: families ?? this.families,
    selected: selected ?? this.selected,
    children: children ?? this.children,
    query: query ?? this.query,
    selectedIds: selectedIds ?? this.selectedIds,
    selecting: selecting ?? this.selecting,
    error: clearError ? null : (error ?? this.error),
    offline: offline ?? this.offline,
    adjusting: adjusting ?? this.adjusting,
    weeklyUnavailable: weeklyUnavailable ?? this.weeklyUnavailable,
  );
}
