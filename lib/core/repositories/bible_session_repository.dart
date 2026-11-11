import 'package:church/core/models/bible/bible_session_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/notification_service.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/family_scope.dart';
import 'package:flutter/foundation.dart';

/// Firestore access for live Bible-reading sessions.
///
/// Queries use equality-only `where` clauses with client-side sorting (same
/// convention as `WeeklyLessonsRepository`) so no composite index is needed.
class BibleSessionRepository {
  final FirebaseFirestore _db;

  BibleSessionRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _sessions =>
      _db.collection('bibleSessions');

  CollectionReference<Map<String, dynamic>> _participants(String sessionId) =>
      _sessions.doc(sessionId).collection('participants');

  /// Deterministic id: at most one reward per child per session, even if
  /// several staff devices try to award at the same time.
  static String rewardTxId(String sessionId, String uid) =>
      'bibleSession_${sessionId}_$uid';

  static bool isStaff(UserModel u) =>
      u.userType == UserType.priest ||
      u.userType == UserType.superServant ||
      u.userType == UserType.servant;

  // ------------------------------------------------------------ sessions

  Future<String> createSession({
    required UserModel host,
    required String title,
    required String bookId,
    required int chapter,
    required List<String> targetClasses,
    required int pointsPerChild,
  }) async {
    final ref = _sessions.doc();
    await ref.set({
      'title': title,
      'hostId': host.id,
      'hostName': host.fullName,
      'targetClasses': targetClasses,
      'status': BibleSessionModel.live,
      'bookId': bookId,
      'chapter': chapter,
      'highlightVerse': null,
      'pointsPerChild': pointsPerChild,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Stream<BibleSessionModel?> watchSession(String id) => _sessions
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? BibleSessionModel.fromDoc(d) : null);

  /// All live sessions, newest first.
  Stream<List<BibleSessionModel>> watchLiveSessions() => _sessions
      .where('status', isEqualTo: BibleSessionModel.live)
      .snapshots()
      .map((s) => _sorted(s.docs.map(BibleSessionModel.fromDoc)));

  /// Recently ended sessions (for staff history), newest first.
  Future<List<BibleSessionModel>> recentEndedSessions({int limit = 30}) async {
    final s = await _sessions
        .where('status', isEqualTo: BibleSessionModel.ended)
        .get();
    return _sorted(s.docs.map(BibleSessionModel.fromDoc)).take(limit).toList();
  }

  static List<BibleSessionModel> _sorted(Iterable<BibleSessionModel> it) {
    final l = it.toList();
    l.sort((a, b) => (b.createdAt ?? DateTime.now())
        .compareTo(a.createdAt ?? DateTime.now()));
    return l;
  }

  /// Host moves everyone to a chapter (clears the highlighted verse).
  Future<void> setPassage(String sessionId, String bookId, int chapter) =>
      _sessions.doc(sessionId).update({
        'bookId': bookId,
        'chapter': chapter,
        'highlightVerse': null,
      });

  Future<void> setHighlightVerse(String sessionId, int? verse) =>
      _sessions.doc(sessionId).update({'highlightVerse': verse});

  Future<void> endSession(String sessionId, String endedBy) =>
      _sessions.doc(sessionId).update({
        'status': BibleSessionModel.ended,
        'endedAt': FieldValue.serverTimestamp(),
        'endedBy': endedBy,
      });

  // -------------------------------------------------------- participants

  Stream<List<BibleSessionParticipant>> watchParticipants(String sessionId) =>
      _participants(sessionId).snapshots().map((s) {
        final l = s.docs.map(BibleSessionParticipant.fromDoc).toList();
        l.sort((a, b) => (a.joinedAt ?? DateTime.now())
            .compareTo(b.joinedAt ?? DateTime.now()));
        return l;
      });

  Future<List<BibleSessionParticipant>> getParticipants(String sessionId) async {
    final s = await _participants(sessionId).get();
    return s.docs.map(BibleSessionParticipant.fromDoc).toList();
  }

  Stream<BibleSessionParticipant?> watchMyParticipation(
          String sessionId, String uid) =>
      _participants(sessionId).doc(uid).snapshots().map(
          (d) => d.exists ? BibleSessionParticipant.fromDoc(d) : null);

  /// Join (or re-join) a live session. The first join creates the
  /// participant doc; later joins only refresh presence — the rules forbid a
  /// participant from touching anything else (e.g. `pointsAwarded`).
  Future<void> join(String sessionId, UserModel user) async {
    final ref = _participants(sessionId).doc(user.id);
    final snap = await ref.get();
    if (snap.exists) {
      await ref.update({
        'active': true,
        'lastSeenAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.set({
        'name': user.fullName,
        'userType': user.userType.code,
        'userClass': user.userClass,
        'joinedAt': FieldValue.serverTimestamp(),
        'lastSeenAt': FieldValue.serverTimestamp(),
        'active': true,
        'pointsAwarded': false,
      });
    }
  }

  Future<void> heartbeat(String sessionId, String uid) =>
      _participants(sessionId).doc(uid).update({
        'active': true,
        'lastSeenAt': FieldValue.serverTimestamp(),
      });

  Future<void> leave(String sessionId, String uid) =>
      _participants(sessionId).doc(uid).update({
        'active': false,
        'leftAt': FieldValue.serverTimestamp(),
      });

  // ------------------------------------------------------- notifications

  /// Push + in-app notification to every child (`userType == 'CH'`) in the
  /// session's target classes (all children when [targetClasses] is empty).
  ///
  /// Uses a single equality query and filters classes on the client, so it
  /// needs no composite index and has no `whereIn` 30-value limit. Sends in
  /// small batches through the existing Supabase `send-notification` edge
  /// function. Returns how many children were notified successfully.
  Future<int> notifyChildrenSessionStarted({
    required String sessionId,
    required String title,
    required String hostName,
    required String passageLabel,
    required List<String> targetClasses,
    required int pointsPerChild,
  }) async {
    final snap =
        await _db.collection('users').where('userType', isEqualTo: 'CH').get();
    final classes = targetClasses.map((c) => c.trim()).toSet();
    final childIds = <String>[
      for (final d in snap.docs)
        if (d.data()['isActive'] != false &&
            (classes.isEmpty ||
                classes.contains(
                    (d.data()['userClass'] ?? '').toString().trim())))
          d.id,
    ];

    final body = pointsPerChild > 0
        ? '$hostName بدأ قراءة $passageLabel — انضم الآن واحصل على $pointsPerChild نقاط'
        : '$hostName بدأ قراءة $passageLabel — انضم الآن';
    final notify = NotificationService();
    var sent = 0;
    const batchSize = 10;
    for (var i = 0; i < childIds.length; i += batchSize) {
      final batch = childIds.skip(i).take(batchSize);
      final results = await Future.wait(batch.map((uid) async {
        try {
          final r = await notify.createUserNotification(
            userId: uid,
            title: 'جلسة قراءة مباشرة الآن 📖',
            body: body,
            type: 'bible_session',
            data: {'type': 'bible_session', 'sessionId': sessionId},
            actionUrl: 'bibleSession?id=$sessionId',
            sendPush: true,
          );
          return r.success;
        } catch (e) {
          debugPrint('Bible session notify failed for $uid: $e');
          return false;
        }
      }));
      sent += results.where((ok) => ok).length;
    }
    return sent;
  }

  // -------------------------------------------------------------- points

  /// Credit a child's coupon points for attending [session], exactly once.
  /// Runs on a staff device (staff may update `users.couponPoints` and create
  /// `pointsTransactions` under the existing rules). Returns true when points
  /// were added by this call.
  Future<bool> awardAttendance({
    required BibleSessionModel session,
    required String childId,
    required String awardedBy,
  }) async {
    if (session.pointsPerChild <= 0) return false;
    final pRef = _participants(session.id).doc(childId);
    final txRef =
        _db.collection('pointsTransactions').doc(rewardTxId(session.id, childId));
    final userRef = _db.collection('users').doc(childId);
    final points = session.pointsPerChild;

    return _db.runTransaction<bool>((tx) async {
      final p = await tx.get(pRef);
      if (!p.exists) return false;
      final pd = p.data()!;
      if (pd['pointsAwarded'] == true || pd['userType'] != 'CH') return false;

      final existing = await tx.get(txRef);
      final user = await tx.get(userRef);
      if (existing.exists) {
        // Already credited (e.g. by another staff device) — just sync the flag.
        tx.update(pRef, {'pointsAwarded': true});
        return false;
      }
      if (!user.exists) return false;

      final current = (user.data()?['couponPoints'] as num?)?.toInt() ?? 0;
      final next = current + points;
      tx.update(userRef, {
        'couponPoints': next,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(txRef, {
        'userId': childId,
        ...FamilyScope.fromUserData(user.data() ?? {}).stampFields,
        'points': points,
        'type': 'ADDITION',
        'reason': 'حضور جلسة قراءة الكتاب المقدس: ${session.title}',
        'sessionId': session.id,
        'adjustedBy': awardedBy,
        'previousBalance': current,
        'newBalance': next,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.update(pRef, {
        'pointsAwarded': true,
        'awardedPoints': points,
        'pointsAwardedAt': FieldValue.serverTimestamp(),
        'awardedBy': awardedBy,
      });
      return true;
    }).timeout(const Duration(seconds: 10));
  }

  /// Award every child who joined but hasn't been credited yet (used when
  /// the session ends, in case the host's app was closed while they joined).
  Future<int> awardAllPending(BibleSessionModel session, String awardedBy) async {
    if (session.pointsPerChild <= 0) return 0;
    var n = 0;
    for (final p in await getParticipants(session.id)) {
      if (!p.isChild || p.pointsAwarded) continue;
      try {
        if (await awardAttendance(
            session: session, childId: p.uid, awardedBy: awardedBy)) {
          n++;
        }
      } catch (e) {
        debugPrint('Bible session award failed for ${p.uid}: $e');
      }
    }
    return n;
  }
}
