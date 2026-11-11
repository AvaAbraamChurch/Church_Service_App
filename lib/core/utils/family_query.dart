import 'package:church/core/models/family_scope.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

extension FamilyQuery<T> on Query<T> {
  /// Adds equality filters on [classField]/[genderField]; returns `this`
  /// when [scope] is null.
  Query<T> inFamily(
    FamilyScope? scope, {
    String classField = 'userClass',
    String genderField = 'userGender',
  }) {
    if (scope == null) return this;
    return where(classField, isEqualTo: scope.userClass)
        .where(genderField, isEqualTo: scope.userGender);
  }
}
