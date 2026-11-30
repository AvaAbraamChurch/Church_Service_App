import '../services/event_notifier.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/liturgy_note.dart';
import '../models/user/user_model.dart';
import '../utils/userType_enum.dart';

class LiturgyNotesRepository {
  final FirebaseFirestore _db;
  LiturgyNotesRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('liturgyNotes');

  /// Servants, super servants, priests and admins may write (see rules).
  static bool canWrite(UserModel u) =>
      u.isAdmin ||
      u.userType == UserType.servant ||
      u.userType == UserType.superServant ||
      u.userType == UserType.priest;

  Stream<List<LiturgyNote>> watchAll() => _col.snapshots().map(
    (s) => [for (final d in s.docs) LiturgyNote.fromMap(d.id, d.data())],
  );

  /// Creates a note (no [id]) or edits one; the author never changes.
  Future<void> save({
    required UserModel author,
    String? id,
    required String title,
    required String body,
    required String section,
  }) async {
    final fields = {
      'title': title.trim(),
      'body': body.trim(),
      'tag': section,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (id == null) {
      final ref = await _col.add({
        ...fields,
        'createdBy': author.id,
        'authorName': author.fullName,
        'createdAt': FieldValue.serverTimestamp(),
      });
      EventNotifier.instance
          .fire(NotifyEvent.liturgyCreated, 'liturgyNotes/${ref.id}');
    } else {
      await _col.doc(id).update(fields);
    }
  }

  Future<void> delete(String id) => _col.doc(id).delete();
}
