import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/attendance/visit_model.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';

/// Loads the raw `users/{id}` document data (null when missing).
typedef UserDataLoader = Future<Map<String, dynamic>?> Function(String userId);

/// Resolves the family of [userId]: from [cachedUsers] when present, otherwise
/// from the user document via [loadUserData]. Returns null when the child
/// cannot be found or the lookup fails (e.g. offline).
Future<FamilyScope?> resolveFamilyScope(
  String userId, {
  List<UserModel>? cachedUsers,
  required UserDataLoader loadUserData,
}) async {
  if (cachedUsers != null) {
    for (final u in cachedUsers) {
      if (u.id == userId) return FamilyScope.ofUser(u);
    }
  }
  try {
    final data =
        await loadUserData(userId).timeout(const Duration(seconds: 3));
    if (data == null) return null;
    return FamilyScope.fromUserData(data);
  } catch (_) {
    return null;
  }
}

/// Returns [a] with `userClass`/`userGender` filled in when either is null
/// (e.g. items queued offline by older builds). Values match
/// `FamilyScope.stampFields` ('' stays ''). Never throws; leaves the
/// fields null if the child's family cannot be resolved.
Future<AttendanceModel> stampAttendanceIfMissing(
  AttendanceModel a, {
  List<UserModel>? cachedUsers,
  required UserDataLoader loadUserData,
}) async {
  if (a.userClass != null && a.userGender != null) return a;
  final scope = await resolveFamilyScope(
    a.userId,
    cachedUsers: cachedUsers,
    loadUserData: loadUserData,
  );
  if (scope == null) return a;
  return a.copyWith(
    userClass: a.userClass ?? scope.userClass,
    userGender: a.userGender ?? scope.userGender,
  );
}

/// Same as [stampAttendanceIfMissing] for visits (keyed by `childId`).
Future<VisitModel> stampVisitIfMissing(
  VisitModel v, {
  List<UserModel>? cachedUsers,
  required UserDataLoader loadUserData,
}) async {
  if (v.userClass != null && v.userGender != null) return v;
  final scope = await resolveFamilyScope(
    v.childId,
    cachedUsers: cachedUsers,
    loadUserData: loadUserData,
  );
  if (scope == null) return v;
  return v.copyWith(
    userClass: v.userClass ?? scope.userClass,
    userGender: v.userGender ?? scope.userGender,
  );
}
