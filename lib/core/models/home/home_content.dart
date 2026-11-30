import 'package:cloud_firestore/cloud_firestore.dart';

/// Staff-edited content for the child home screen, stored in
/// `settings/homeContent` (staff can already write `settings`).
class HomeContent {
  /// Today's liturgical note («طقس اليوم»), e.g. the Synaxarium headline.
  final String todayNote;

  /// One short daily challenge («تحدي المحبة اليومي»).
  final String dailyChallenge;

  /// `hymns/{id}` featured as «لحن الأسبوع»; empty = none.
  final String hymnOfWeekId;

  const HomeContent({
    this.todayNote = '',
    this.dailyChallenge = '',
    this.hymnOfWeekId = '',
  });

  bool get isEmpty =>
      todayNote.isEmpty && dailyChallenge.isEmpty && hymnOfWeekId.isEmpty;

  factory HomeContent.fromMap(Map<String, dynamic>? d) => HomeContent(
    todayNote: (d?['todayNote'] ?? '').toString().trim(),
    dailyChallenge: (d?['dailyChallenge'] ?? '').toString().trim(),
    hymnOfWeekId: (d?['hymnOfWeekId'] ?? '').toString().trim(),
  );

  Map<String, dynamic> toMap() => {
    'todayNote': todayNote.trim(),
    'dailyChallenge': dailyChallenge.trim(),
    'hymnOfWeekId': hymnOfWeekId.trim(),
  };
}

class HomeContentRepository {
  final FirebaseFirestore _db;
  HomeContentRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.collection('settings').doc('homeContent');

  Stream<HomeContent> watch() =>
      _doc.snapshots().map((s) => HomeContent.fromMap(s.data()));

  Future<void> save(HomeContent c, {required String updatedBy}) => _doc.set({
    ...c.toMap(),
    'updatedBy': updatedBy,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));
}
