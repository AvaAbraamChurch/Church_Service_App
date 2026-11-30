import 'package:cloud_firestore/cloud_firestore.dart';

/// A child's recorded recitation of a hymn, reviewed by a servant of their
/// family. Stored at `hymnRecitations/{hymnId}_{childId}` (one per hymn per
/// child; re-recording replaces it until it is approved).
class HymnRecitation {
  static const pending = 'pending';
  static const approved = 'approved';
  static const needsWork = 'needsWork';

  final String id;
  final String hymnId;
  final String hymnTitle;
  final String childId;
  final String childName;
  final String userClass;
  final String userGender;
  final String audioUrl;
  final int durationSec;
  final String status;
  final String servantNote;
  final String reviewedBy;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  const HymnRecitation({
    required this.id,
    required this.hymnId,
    required this.hymnTitle,
    required this.childId,
    required this.childName,
    required this.userClass,
    required this.userGender,
    required this.audioUrl,
    this.durationSec = 0,
    this.status = pending,
    this.servantNote = '',
    this.reviewedBy = '',
    this.createdAt,
    this.reviewedAt,
  });

  static String docId(String hymnId, String childId) => '${hymnId}_$childId';

  bool get isApproved => status == approved;
  bool get isPending => status == pending;
  bool get needsRetry => status == needsWork;

  factory HymnRecitation.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const <String, dynamic>{};
    DateTime? ts(Object? v) => v is Timestamp ? v.toDate() : null;
    return HymnRecitation(
      id: d.id,
      hymnId: (m['hymnId'] ?? '').toString(),
      hymnTitle: (m['hymnTitle'] ?? '').toString(),
      childId: (m['childId'] ?? '').toString(),
      childName: (m['childName'] ?? '').toString(),
      userClass: (m['userClass'] ?? '').toString(),
      userGender: (m['userGender'] ?? '').toString(),
      audioUrl: (m['audioUrl'] ?? '').toString(),
      durationSec: (m['durationSec'] as num?)?.toInt() ?? 0,
      status: (m['status'] ?? pending).toString(),
      servantNote: (m['servantNote'] ?? '').toString(),
      reviewedBy: (m['reviewedBy'] ?? '').toString(),
      createdAt: ts(m['createdAt']),
      reviewedAt: ts(m['reviewedAt']),
    );
  }
}
