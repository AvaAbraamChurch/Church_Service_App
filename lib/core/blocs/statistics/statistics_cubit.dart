import 'package:church/core/blocs/statistics/statistics_state.dart';
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/attendance/visit_model.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/attendance_repository.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/repositories/visit_repository.dart';
import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:church/core/utils/family_query.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

export 'package:church/core/blocs/statistics/statistics_state.dart';

class StatisticsCubit extends Cubit<StatisticsState> {
  final UserModel viewer;
  final FirebaseFirestore _firestore;
  final DateTime Function() _now;
  final UsersRepository _users;
  final AttendanceRepository _attendance;
  final VisitRepository _visits;
  int _seq = 0;

  StatisticsCubit({
    required this.viewer,
    FirebaseFirestore? firestore,
    DateTime Function()? now,
    UsersRepository? users,
    AttendanceRepository? attendance,
    VisitRepository? visits,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _now = now ?? DateTime.now,
       _users = users ?? UsersRepository(firestore: firestore),
       _attendance = attendance ?? AttendanceRepository(firestore: firestore),
       _visits = visits ?? VisitRepository(firestore: firestore),
       super(const StatisticsState(loading: true));

  bool get _isPriest => viewer.userType == UserType.priest;

  bool _canGoNext(int y, int m) {
    final n = _now();
    return y * 12 + m < n.year * 12 + n.month;
  }

  /// Loads the families the viewer may see, selects the first one and shows
  /// the current month.
  Future<void> load() async {
    final n = _now();
    emit(
      state.copyWith(
        loading: true,
        clearError: true,
        year: n.year,
        month: n.month,
        canGoNext: false,
      ),
    );
    try {
      final List<UserModel> kids;
      if (viewer.userType == UserType.servant && !viewer.isAdmin) {
        if (!FamilyScope.ofUser(viewer).isComplete) {
          emit(
            StatisticsState(
              error: 'تعذر تحديد أسرتك',
              year: n.year,
              month: n.month,
            ),
          );
          return;
        }
        kids = const [];
      } else if (_isPriest || viewer.isAdmin) {
        kids = await _users.getUsersByMultipleTypesForPriest(['CH']).first;
      } else {
        kids = await _users.getUsersByMultipleTypesAndGender([
          'CH',
        ], viewer.gender.code).first;
      }
      final families = familyOptionsFor(viewer, kids);
      if (isClosed) return;
      emit(state.copyWith(families: families, loading: false));
      if (families.isEmpty) return;
      await selectFamily(families.first);
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, error: 'تعذر تحميل البيانات'));
    }
  }

  Future<void> selectFamily(FamilyOption f) async {
    if (isClosed) return;
    final seq = ++_seq;
    emit(
      state.copyWith(
        loading: true,
        selected: f,
        clearStats: true,
        clearError: true,
        availableMonths: const [],
      ),
    );
    try {
      final earliest = await _attendance.earliestFamilyAttendance(f.scope);
      if (isClosed || seq != _seq) return;
      final n = _now();
      final months = <(int, int)>[];
      var y = n.year, m = n.month;
      final startIdx = earliest == null
          ? y * 12 + m
          : earliest.year * 12 + earliest.month;
      while (y * 12 + m >= startIdx) {
        months.add((y, m));
        m--;
        if (m == 0) {
          m = 12;
          y--;
        }
      }
      emit(state.copyWith(availableMonths: months));
      await _loadStats(seq);
    } catch (e) {
      if (isClosed || seq != _seq) return;
      emit(state.copyWith(loading: false, error: 'تعذر تحميل البيانات'));
    }
  }

  Future<void> previousMonth() async {
    if (!state.canGoPrev) return;
    await selectMonth(
      state.month == 1 ? state.year - 1 : state.year,
      state.month == 1 ? 12 : state.month - 1,
    );
  }

  Future<void> nextMonth() async {
    if (!state.canGoNext) return;
    await selectMonth(
      state.month == 12 ? state.year + 1 : state.year,
      state.month == 12 ? 1 : state.month + 1,
    );
  }

  Future<void> selectMonth(int year, int month) async {
    if (isClosed || state.selected == null) return;
    if (year * 12 + month > _now().year * 12 + _now().month) return; // future
    final seq = ++_seq;
    emit(
      state.copyWith(
        year: year,
        month: month,
        canGoNext: _canGoNext(year, month),
        loading: true,
        clearStats: true,
        clearError: true,
      ),
    );
    await _loadStats(seq);
  }

  /// Priest only: switch between children (`CH`) and servants (`SV`).
  Future<void> setUserType(String type) async {
    if (!_isPriest || (type != 'CH' && type != 'SV')) return;
    if (type == state.userType) return;
    final seq = ++_seq;
    emit(
      state.copyWith(
        userType: type,
        loading: true,
        clearStats: true,
        clearError: true,
      ),
    );
    await _loadStats(seq);
  }

  /// One-shot server read of the family's users of [type]; falls back to the
  /// cache-capable source when the server is unreachable.
  Future<List<UserModel>> _fetchMembers(FamilyScope scope, String type) async {
    try {
      return await _users.fetchUsersByMultipleTypes(scope.userClass, [
        type,
      ], scope.userGender);
    } catch (_) {
      return _users.fetchUsersByMultipleTypes(
        scope.userClass,
        [type],
        scope.userGender,
        source: Source.serverAndCache,
      );
    }
  }

  Future<void> _loadStats(int seq) async {
    final f = state.selected;
    if (f == null) return;
    final year = state.year, month = state.month;
    try {
      final scope = f.scope;
      final monthStart = DateTime(year, month, 1);
      final nextMonthStart = DateTime(year, month + 1, 1);
      final results = await Future.wait<Object>([
        _fetchMembers(scope, state.userType),
        _attendance.getFamilyAttendance(
          scope,
          DateTime(year, month, 1 - 20), // needs-visit window reaches back
          nextMonthStart,
        ),
        _visits.getFamilyVisits(scope, monthStart, nextMonthStart),
        _firestore
            .collection('pointsTransactions')
            .inFamily(scope)
            .where(
              'createdAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart),
            )
            .where('createdAt', isLessThan: Timestamp.fromDate(nextMonthStart))
            .get(),
      ]);
      final members = results[0] as List<UserModel>;
      final attendance = results[1] as List<AttendanceModel>;
      final visits = results[2] as List<VisitModel>;
      final txSnap = results[3] as QuerySnapshot<Map<String, dynamic>>;
      if (isClosed || seq != _seq) return;
      final stats = StatisticsCalculator.compute(
        year: year,
        month: month,
        today: _now(),
        children: members,
        attendance: attendance,
        visits: visits,
        pointsTransactions: txSnap.docs.map((d) => d.data()).toList(),
      );
      emit(state.copyWith(loading: false, stats: stats));
    } catch (e) {
      if (isClosed || seq != _seq) return;
      emit(state.copyWith(loading: false, error: 'تعذر تحميل البيانات'));
    }
  }
}
