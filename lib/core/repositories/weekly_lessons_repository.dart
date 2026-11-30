import 'package:church/core/services/event_notifier.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/curriculum/weekly_lesson_model.dart';

/// Repository for managing weekly curriculum lessons with Firestore.
///
/// Queries intentionally avoid `.where(...).orderBy(...)` combinations that
/// would require a manually-created Firestore composite index (this bit the
/// app once already with `pointsTransactions` — see `firestore.indexes.json`
/// history). Instead we filter with equality-only `where` clauses (which
/// Firestore supports without a custom index) and sort client-side.
class WeeklyLessonsRepository {
  final FirebaseFirestore _firestore;
  final String _collectionPath;

  WeeklyLessonsRepository({
    FirebaseFirestore? firestore,
    String collectionPath = 'weeklyLessons',
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _collectionPath = collectionPath;

  CollectionReference get _lessonsCollection =>
      _firestore.collection(_collectionPath);

  List<WeeklyLessonModel> _sortedByWeek(List<WeeklyLessonModel> lessons) {
    final sorted = List<WeeklyLessonModel>.from(lessons);
    sorted.sort((a, b) {
      final aDate = a.weekOf ?? a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = b.weekOf ?? b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate); // newest first
    });
    return sorted;
  }

  // ==================== STREAM METHODS ====================

  /// All lessons (any status) for a class — used by the servant/priest
  /// authoring screen for their assigned class(es).
  Stream<List<WeeklyLessonModel>> watchLessonsByClass(String className) {
    return _lessonsCollection
        .where('className', isEqualTo: className)
        .snapshots()
        .map(
          (snapshot) => _sortedByWeek(
            snapshot.docs
                .map(
                  (doc) => WeeklyLessonModel.fromFirestore(
                    doc.data() as Map<String, dynamic>,
                    doc.id,
                  ),
                )
                .toList(),
          ),
        );
  }

  /// Published lessons only for a class — used by the children's view.
  Stream<List<WeeklyLessonModel>> watchPublishedLessonsByClass(
    String className,
  ) {
    return _lessonsCollection
        .where('className', isEqualTo: className)
        .where('status', isEqualTo: WeeklyLessonStatus.published.key)
        .snapshots()
        .map(
          (snapshot) => _sortedByWeek(
            snapshot.docs
                .map(
                  (doc) => WeeklyLessonModel.fromFirestore(
                    doc.data() as Map<String, dynamic>,
                    doc.id,
                  ),
                )
                .toList(),
          ),
        );
  }

  Stream<WeeklyLessonModel?> watchLesson(String lessonId) {
    return _lessonsCollection.doc(lessonId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return WeeklyLessonModel.fromFirestore(
        doc.data() as Map<String, dynamic>,
        doc.id,
      );
    });
  }

  // ==================== CRUD METHODS ====================

  Future<WeeklyLessonModel?> getLessonById(String lessonId) async {
    final doc = await _lessonsCollection.doc(lessonId).get();
    if (!doc.exists) return null;
    return WeeklyLessonModel.fromFirestore(
      doc.data() as Map<String, dynamic>,
      doc.id,
    );
  }

  Future<List<WeeklyLessonModel>> getLessonsByClass(String className) async {
    final snapshot = await _lessonsCollection
        .where('className', isEqualTo: className)
        .get();
    return _sortedByWeek(
      snapshot.docs
          .map(
            (doc) => WeeklyLessonModel.fromFirestore(
              doc.data() as Map<String, dynamic>,
              doc.id,
            ),
          )
          .toList(),
    );
  }

  Future<String> addLesson(WeeklyLessonModel lesson) async {
    final data = lesson.toJson();
    data['createdAt'] = Timestamp.fromDate(DateTime.now());
    final docRef = await _lessonsCollection.add(data);
    if (data['status'] == WeeklyLessonStatus.published.key) {
      EventNotifier.instance.fire(
          NotifyEvent.lessonPublished, '${_lessonsCollection.path}/${docRef.id}');
    }
    return docRef.id;
  }

  Future<void> updateLesson(
    String lessonId,
    Map<String, dynamic> data,
  ) async {
    data['updatedAt'] = FieldValue.serverTimestamp();
    await _lessonsCollection.doc(lessonId).update(data);
  }

  Future<void> publishLesson(String lessonId) async {
    await updateLesson(lessonId, {
      'status': WeeklyLessonStatus.published.key,
    });
    EventNotifier.instance.fire(
        NotifyEvent.lessonPublished, '${_lessonsCollection.path}/$lessonId');
  }

  Future<void> unpublishLesson(String lessonId) async {
    await updateLesson(lessonId, {'status': WeeklyLessonStatus.draft.key});
  }

  Future<void> deleteLesson(String lessonId) async {
    await _lessonsCollection.doc(lessonId).delete();
  }
}
