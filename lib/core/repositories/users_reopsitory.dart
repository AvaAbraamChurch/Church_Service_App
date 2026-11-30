import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/active_family.dart';
import 'package:church/core/services/family_restamp_service.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class UsersRepository {
  final FirebaseFirestore _firestore;

  UsersRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  Future<void> addUser(Map<String, dynamic> userData) async {
    try {
      await _firestore.collection('users').add(userData);
    } catch (e) {
      throw Exception('Error adding user: $e');
    }
  }

  Future<void> updateUser(String userId, Map<String, dynamic> userData) async {
    try {
      await _firestore.collection('users').doc(userId).update(userData);
    } catch (e) {
      throw Exception('Error updating user: $e');
    }
  }

  Future<void> deleteUser(String userId) async {
    try {
      await _firestore.collection('users').doc(userId).delete();
    } catch (e) {
      throw Exception('Error deleting user: $e');
    }
  }

  Stream<List<Map<String, dynamic>>> getUsers() {
    return _firestore.collection('users').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) => {'id': doc.id, ...doc.data()}).toList();
    });
  }

  // New method to get user by userType
  Stream<List<UserModel>> getUsersByType(String userType) {
    return _firestore
        .collection('users')
        .where('userType', isEqualTo: userType)
        .orderBy('fullName')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => UserModel.fromJson(
                  doc.data()..putIfAbsent('id', () => doc.id),
                ),
              )
              .toList(),
        );
  }

  Stream<List<UserModel>> getUsersByMultipleTypesAndGender(
    List<String> userTypes,
    String gender,
  ) {
    return _firestore
        .collection('users')
        .where('userType', whereIn: userTypes)
        .where('gender', isEqualTo: gender)
        .orderBy('fullName')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => UserModel.fromJson(
                  doc.data()..putIfAbsent('id', () => doc.id),
                ),
              )
              .toList(),
        );
  }

  Stream<List<UserModel>> getUsersByMultipleTypes(
    String userClass,
    List<String> userTypes,
    String gender,
  ) {
    return _firestore
        .collection('users')
        .where('userType', whereIn: userTypes)
        .where('userClass', isEqualTo: userClass)
        .where('gender', isEqualTo: gender)
        .orderBy('fullName')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => UserModel.fromJson(
                  doc.data()..putIfAbsent('id', () => doc.id),
                ),
              )
              .toList(),
        );
  }

  /// One-shot variant of [getUsersByMultipleTypes] (same filters). Reads from
  /// the server by default so balances are never served from the local cache.
  Future<List<UserModel>> fetchUsersByMultipleTypes(
    String userClass,
    List<String> userTypes,
    String gender, {
    Source source = Source.server,
  }) async {
    final snapshot = await _firestore
        .collection('users')
        .where('userType', whereIn: userTypes)
        .where('userClass', isEqualTo: userClass)
        .where('gender', isEqualTo: gender)
        .orderBy('fullName')
        .get(GetOptions(source: source));
    return snapshot.docs
        .map((doc) =>
            UserModel.fromJson(doc.data()..putIfAbsent('id', () => doc.id)))
        .toList();
  }

  Stream<List<UserModel>> getUsersByMultipleTypesForPriest(
    List<String> userTypes,
  ) {
    return _firestore
        .collection('users')
        .where('userType', whereIn: userTypes)
        .orderBy('fullName')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => UserModel.fromJson(
                  doc.data()..putIfAbsent('id', () => doc.id),
                ),
              )
              .toList(),
        );
  }

  /// Raw `users/{userId}` document data, or null when it does not exist.
  Future<Map<String, dynamic>?> getUserDataById(String userId) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    return doc.exists ? doc.data() : null;
  }

  Future<UserModel> getUserById(String userId) async {
    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      if (doc.exists) {
        return ActiveFamily.applyForMe(
          UserModel.fromJson(doc.data()!..putIfAbsent('id', () => doc.id)),
        );
      }
      return Future.error('User not found');
    } catch (e) {
      throw Exception('Error fetching user: $e');
    }
  }

  // Stream alternative to get user by ID
  Stream<UserModel?> getUserByIdStream(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .snapshots()
        .map(
          (doc) => doc.exists && doc.data() != null
              ? ActiveFamily.applyForMe(
                  UserModel.fromJson(doc.data()!..putIfAbsent('id', () => doc.id)),
                )
              : null,
        );
  }


  Stream<List<UserModel>> getUsersByClassAndTypeStream(List<String> userClass, List<String> userType) {
    return _firestore
        .collection('users')
        .where('userType', whereIn: userType)
        .where('userClass', whereIn: userClass)
        .orderBy('fullName')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
          .map(
            (doc) => UserModel.fromJson(
          doc.data()..putIfAbsent('id', () => doc.id),
        ),
      )
          .toList(),
    );
  }





  /// Move a set of users to [newClass] in one (chunked) batch. Used by the
  /// 'transfer children between classes' admin flow. `newClass` must be a
  /// class NAME from the `classes` collection (same value assigned in the
  /// edit-user screen), so moved children keep correct store/competition/
  /// curriculum/attendance scoping.
  Future<void> transferUsersToClass(
    List<String> userIds,
    String newClass,
  ) async {
    if (userIds.isEmpty) return;
    const chunkSize = 400; // Firestore caps a batch at 500 writes.
    for (var i = 0; i < userIds.length; i += chunkSize) {
      final batch = _firestore.batch();
      for (final id in userIds.skip(i).take(chunkSize)) {
        batch.update(_firestore.collection('users').doc(id), {
          'userClass': newClass,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }

    // Re-stamp each moved child's history with his new family.
    await FamilyRestampService(firestore: _firestore).restampUsers(userIds);
  }

}
