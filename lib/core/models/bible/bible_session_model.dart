import 'package:church/core/models/bible/bible_models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// A live group Bible-reading session ("جلسة قراءة جماعية").
///
/// Firestore: `bibleSessions/{id}` with a `participants/{uid}` subcollection.
/// The host (any servant / super-servant / priest) controls the passage that
/// every participant sees; children who join are credited [pointsPerChild]
/// coupon points automatically (once per session).
class BibleSessionModel {
  final String id;
  final String title;
  final String hostId;
  final String hostName;

  /// Class names (`classes.name`) allowed to join; empty = every class.
  final List<String> targetClasses;

  /// 'live' | 'ended'
  final String status;
  final String bookId;
  final int chapter;

  /// Verse the host is pointing at right now (highlighted for everyone).
  final int? highlightVerse;
  final int pointsPerChild;
  final DateTime? createdAt;
  final DateTime? endedAt;

  const BibleSessionModel({
    required this.id,
    required this.title,
    required this.hostId,
    required this.hostName,
    required this.targetClasses,
    required this.status,
    required this.bookId,
    required this.chapter,
    this.highlightVerse,
    required this.pointsPerChild,
    this.createdAt,
    this.endedAt,
  });

  static const String live = 'live';
  static const String ended = 'ended';

  bool get isLive => status == live;

  BiblePassage get passage => BiblePassage(bookId: bookId, chapter: chapter);

  bool isOpenToClass(String className) =>
      targetClasses.isEmpty || targetClasses.contains(className.trim());

  factory BibleSessionModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return BibleSessionModel(
      id: doc.id,
      title: (d['title'] ?? '').toString(),
      hostId: (d['hostId'] ?? '').toString(),
      hostName: (d['hostName'] ?? '').toString(),
      targetClasses: List<String>.from(d['targetClasses'] ?? const []),
      status: (d['status'] ?? ended).toString(),
      bookId: (d['bookId'] ?? 'JHN').toString(),
      chapter: (d['chapter'] as num?)?.toInt() ?? 1,
      highlightVerse: (d['highlightVerse'] as num?)?.toInt(),
      pointsPerChild: (d['pointsPerChild'] as num?)?.toInt() ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      endedAt: (d['endedAt'] as Timestamp?)?.toDate(),
    );
  }
}

class BibleSessionParticipant {
  final String uid;
  final String name;

  /// UserType code: CH / SV / SS / PR.
  final String userType;
  final String userClass;
  final DateTime? joinedAt;
  final DateTime? lastSeenAt;
  final bool active;
  final bool pointsAwarded;
  final int awardedPoints;

  const BibleSessionParticipant({
    required this.uid,
    required this.name,
    required this.userType,
    required this.userClass,
    this.joinedAt,
    this.lastSeenAt,
    required this.active,
    required this.pointsAwarded,
    required this.awardedPoints,
  });

  bool get isChild => userType == 'CH';

  /// Considered online if the app sent a heartbeat in the last 2 minutes.
  bool get isOnline =>
      active &&
      lastSeenAt != null &&
      DateTime.now().difference(lastSeenAt!) < const Duration(minutes: 2);

  factory BibleSessionParticipant.fromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return BibleSessionParticipant(
      uid: doc.id,
      name: (d['name'] ?? '').toString(),
      userType: (d['userType'] ?? 'CH').toString(),
      userClass: (d['userClass'] ?? '').toString(),
      joinedAt: (d['joinedAt'] as Timestamp?)?.toDate(),
      lastSeenAt: (d['lastSeenAt'] as Timestamp?)?.toDate(),
      active: d['active'] == true,
      pointsAwarded: d['pointsAwarded'] == true,
      awardedPoints: (d['awardedPoints'] as num?)?.toInt() ?? 0,
    );
  }
}
