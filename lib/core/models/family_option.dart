import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/active_family.dart';
import 'package:church/core/utils/userType_enum.dart';

/// A family (class + gender) the viewer may pick.
class FamilyOption {
  final FamilyScope scope;
  const FamilyOption(this.scope);

  /// `class — بنين` or `class — بنات`.
  String get label =>
      '${scope.userClass} — ${scope.userGender == 'F' ? 'بنات' : 'بنين'}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is FamilyOption && other.scope == scope;

  @override
  int get hashCode => scope.hashCode;
}

/// The families [viewer] may see. A servant (unless `isAdmin`) sees each of
/// his classes in his gender (see ActiveFamily); everyone else sees the complete families found in
/// [children] (already filtered by role), sorted by class then boys first.
List<FamilyOption> familyOptionsFor(UserModel viewer, List<UserModel> children) {
  if (viewer.userType == UserType.servant && !viewer.isAdmin) {
    final gender = FamilyScope.ofUser(viewer).userGender;
    return [
      for (final c in ActiveFamily.classesOf(viewer))
        if (FamilyScope(userClass: c, userGender: gender).isComplete)
          FamilyOption(FamilyScope(userClass: c, userGender: gender)),
    ];
  }
  final scopes = <FamilyScope>{};
  for (final k in children) {
    final s = FamilyScope.ofUser(k);
    if (s.isComplete) scopes.add(s);
  }
  final sorted = scopes.toList()
    ..sort((a, b) {
      final c = a.userClass.compareTo(b.userClass);
      return c != 0 ? c : b.userGender.compareTo(a.userGender); // M before F
    });
  return sorted.map(FamilyOption.new).toList();
}
