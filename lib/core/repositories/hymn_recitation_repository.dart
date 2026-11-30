import 'package:church/core/services/event_notifier.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/family_scope.dart';
import '../models/hymn_model.dart';
import '../models/hymn_recitation.dart';
import '../models/user/user_model.dart';

class HymnRecitationException implements Exception {
  final String messageAr;
  const HymnRecitationException(this.messageAr);
  @override
  String toString() => messageAr;
}

class HymnRecitationRepository {
  final FirebaseFirestore _db;
  HymnRecitationRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('hymnRecitations');

  /// The child's own recitations, keyed by hymn id.
  Stream<Map<String, HymnRecitation>> watchMine(String childId) => _col
      .where('childId', isEqualTo: childId)
      .snapshots()
      .map(
        (s) => {
          for (final d in s.docs)
            HymnRecitation.fromDoc(d).hymnId: HymnRecitation.fromDoc(d),
        },
      );

  /// Recitations waiting for review. A family servant passes their [scope]
  /// (the rules only let them list their own family); priests pass null.
  Stream<List<HymnRecitation>> watchPending({FamilyScope? scope}) {
    Query<Map<String, dynamic>> q = _col.where(
      'status',
      isEqualTo: HymnRecitation.pending,
    );
    if (scope != null) {
      q = q
          .where('userClass', isEqualTo: scope.userClass)
          .where('userGender', isEqualTo: scope.userGender);
    }
    return q.snapshots().map((s) {
      final list = s.docs.map(HymnRecitation.fromDoc).toList()
        ..sort(
          (a, b) => (a.createdAt ?? DateTime(0)).compareTo(
            b.createdAt ?? DateTime(0),
          ),
        );
      return list;
    });
  }

  /// Recently reviewed recitations (approved or needs-work), newest first.
  Stream<List<HymnRecitation>> watchReviewed({
    FamilyScope? scope,
    int limit = 40,
  }) {
    Query<Map<String, dynamic>> q = _col.where(
      'status',
      whereIn: [HymnRecitation.approved, HymnRecitation.needsWork],
    );
    if (scope != null) {
      q = q
          .where('userClass', isEqualTo: scope.userClass)
          .where('userGender', isEqualTo: scope.userGender);
    }
    return q.snapshots().map((s) {
      final list = s.docs.map(HymnRecitation.fromDoc).toList()
        ..sort(
          (a, b) => (b.reviewedAt ?? DateTime(0)).compareTo(
            a.reviewedAt ?? DateTime(0),
          ),
        );
      return list.take(limit).toList();
    });
  }

  /// Sends (or re-sends) a recording for review. Refused once the hymn is
  /// already approved, or when the child's family data is incomplete.
  Future<void> submit({
    required UserModel child,
    required HymnModel hymn,
    required String audioUrl,
    required int durationSec,
  }) async {
    final scope = FamilyScope.ofUser(child);
    if (!scope.isComplete) {
      throw const HymnRecitationException(
        'بيانات الأسرة ناقصة — كلّم خادم الفصل',
      );
    }
    final ref = _col.doc(HymnRecitation.docId(hymn.id, child.id));
    final existing = await ref.get();
    if (existing.exists &&
        existing.data()?['status'] == HymnRecitation.approved) {
      throw const HymnRecitationException('اللحن ده اتعتمد خلاص 👏');
    }
    await ref.set({
      'hymnId': hymn.id,
      'hymnTitle': hymn.arabicTitle.isNotEmpty ? hymn.arabicTitle : hymn.title,
      'childId': child.id,
      'childName': child.fullName,
      ...scope.stampFields,
      'audioUrl': audioUrl,
      'durationSec': durationSec,
      'status': HymnRecitation.pending,
      'servantNote': '',
      'reviewedBy': '',
      'createdAt': FieldValue.serverTimestamp(),
      'reviewedAt': null,
    });
    EventNotifier.instance
        .fire(NotifyEvent.recitationSubmitted, 'hymnRecitations/${ref.id}');
  }

  /// Servant decision: approve (hymn counts as memorised) or ask for another
  /// try with a short [note].
  Future<void> review({
    required String recitationId,
    required bool approve,
    required String reviewerId,
    String note = '',
  }) async {
    await _col.doc(recitationId).update({
      'status': approve ? HymnRecitation.approved : HymnRecitation.needsWork,
      'servantNote': note.trim(),
      'reviewedBy': reviewerId,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    EventNotifier.instance
        .fire(NotifyEvent.recitationReviewed, 'hymnRecitations/$recitationId');
  }
}
