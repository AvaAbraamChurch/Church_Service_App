import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';

/// A child's "family": the combination of class (أسرة) and gender.
///
/// Used to stamp Firestore writes with the family they belong to and to
/// restrict reads to a servant's own family.
class FamilyScope {
  /// Class name, trimmed.
  final String userClass;

  /// 'M' or 'F', trimmed.
  final String userGender;

  const FamilyScope({required this.userClass, required this.userGender});

  /// Gender is canonicalised from the raw stored value exactly like
  /// [FamilyScope.fromUserData] (missing/unparseable -> ''). Models built in
  /// code (no raw value) use their [UserModel.gender].
  factory FamilyScope.ofUser(UserModel user) => FamilyScope(
        userClass: user.userClass.trim(),
        userGender: user.rawGender == null
            ? user.gender.code.trim()
            : (tryParseGender(user.rawGender)?.code ?? ''),
      );

  /// Builds a scope from a raw user/child document. Supports the legacy
  /// `class` key when `userClass` is absent. Gender is canonicalised to
  /// 'M'/'F' (accepts codes, English and Arabic words); unrecognised or
  /// missing values yield '' so [isComplete] is false.
  factory FamilyScope.fromUserData(Map<String, dynamic> data) => FamilyScope(
        userClass: (data['userClass'] ?? data['class'] ?? '').toString().trim(),
        userGender: tryParseGender(data['gender']?.toString())?.code ?? '',
      );

  /// The scope a [viewer] is restricted to, or null when unrestricted.
  /// Only servants are restricted to their own family; an admin servant is
  /// treated like a priest (unrestricted).
  static FamilyScope? restrictionFor(UserModel viewer) =>
      viewer.userType == UserType.servant && !viewer.isAdmin
          ? FamilyScope.ofUser(viewer)
          : null;

  bool get isComplete => userClass.isNotEmpty && userGender.isNotEmpty;

  Map<String, String> get stampFields =>
      {'userClass': userClass, 'userGender': userGender};

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FamilyScope &&
          other.userClass == userClass &&
          other.userGender == userGender;

  @override
  int get hashCode => Object.hash(userClass, userGender);

  @override
  String toString() =>
      'FamilyScope(userClass: $userClass, userGender: $userGender)';
}
