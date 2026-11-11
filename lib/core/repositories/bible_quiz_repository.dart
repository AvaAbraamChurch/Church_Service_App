import 'dart:convert';
import 'dart:math';

import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/family_scope.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Why a quiz submission was refused. [code] is the server's reason:
/// quiz_closed, wrong_code, class_not_allowed, already_submitted,
/// quiz_not_found, wrong_answer_count, network, server.
class BibleQuizSubmitException implements Exception {
  final String code;
  const BibleQuizSubmitException(this.code);

  String get messageAr => switch (code) {
    'quiz_closed' => 'المسابقة اتقفلت — مش قادرين نستلم إجاباتك.',
    'wrong_code' => 'الكود ده قديم — اطلب من الخادم الكود الجديد وامسحه تاني.',
    'class_not_allowed' => 'المسابقة دي مش لفصلك.',
    'already_submitted' => 'إنت بعت إجاباتك قبل كده.',
    'quiz_not_found' => 'المسابقة دي اتمسحت.',
    'network' => 'تعذر إرسال الإجابات، تحقق من الاتصال وجرّب تاني',
    _ => 'حصلت مشكلة في إرسال الإجابات، جرّب تاني',
  };

  @override
  String toString() => 'BibleQuizSubmitException($code)';
}

/// The answer key of a quiz (staff only).
class BibleQuizKey {
  /// Encoded correct answer per question, see [BibleQuizAnswers].
  final List<String> answers;
  final String code;
  const BibleQuizKey({required this.answers, required this.code});
}

/// Firestore access for QR-unlocked Bible-study quizzes.
///
/// Grading and points follow the same model as live Bible sessions: a staff
/// device (which may already update `users.couponPoints` and create
/// `pointsTransactions`) grades each submission once, using a deterministic
/// transaction id so two staff devices can never credit a child twice.
/// Children never receive the answer key.
class BibleQuizRepository {
  final FirebaseFirestore _db;

  BibleQuizRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _quizzes =>
      _db.collection('bibleQuizzes');

  DocumentReference<Map<String, dynamic>> _keyRef(String quizId) =>
      _quizzes.doc(quizId).collection('private').doc('key');

  CollectionReference<Map<String, dynamic>> _submissions(String quizId) =>
      _quizzes.doc(quizId).collection('submissions');

  static String rewardTxId(String quizId, String uid) =>
      'bibleQuiz_${quizId}_$uid';

  static bool isStaff(UserModel u) =>
      u.userType == UserType.priest ||
      u.userType == UserType.superServant ||
      u.userType == UserType.servant;

  /// 20 random characters — unguessable, and short enough for a small QR.
  static String generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(20, (_) => chars[r.nextInt(chars.length)]).join();
  }

  // ------------------------------------------------------------- quizzes

  Future<String> createQuiz({
    required UserModel host,
    required String title,
    required String description,
    required List<String> targetClasses,
    required List<BibleQuizQuestion> questions,
    required List<String> answers,
    required int pointsPerCorrect,
  }) async {
    final ref = _quizzes.doc();
    final batch = _db.batch();
    batch.set(ref, {
      'title': title,
      'description': description,
      'createdBy': host.id,
      'createdByName': host.fullName,
      'targetClasses': targetClasses,
      'questions': [for (final q in questions) q.toMap()],
      'pointsPerCorrect': pointsPerCorrect,
      'isOpen': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_keyRef(ref.id), {'answers': answers, 'code': generateCode()});
    await batch.commit();
    return ref.id;
  }

  /// Edits a quiz. The QR code stays the same, so printed copies keep
  /// working.
  Future<void> updateQuiz({
    required String quizId,
    required String title,
    required String description,
    required List<String> targetClasses,
    required List<BibleQuizQuestion> questions,
    required List<String> answers,
    required int pointsPerCorrect,
  }) async {
    final batch = _db.batch();
    batch.update(_quizzes.doc(quizId), {
      'title': title,
      'description': description,
      'targetClasses': targetClasses,
      'questions': [for (final q in questions) q.toMap()],
      'pointsPerCorrect': pointsPerCorrect,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_keyRef(quizId), {'answers': answers}, SetOptions(merge: true));
    await batch.commit();
  }

  /// Issues a new QR code. Previously printed copies stop working.
  Future<String> regenerateCode(String quizId) async {
    final code = generateCode();
    await _keyRef(quizId).set({'code': code}, SetOptions(merge: true));
    return code;
  }

  Future<void> setOpen(String quizId, bool open) => _quizzes.doc(quizId).update(
    {'isOpen': open, 'updatedAt': FieldValue.serverTimestamp()},
  );

  Future<BibleQuizModel?> getQuiz(String id) async {
    final d = await _quizzes.doc(id).get();
    return d.exists ? BibleQuizModel.fromDoc(d) : null;
  }

  Stream<BibleQuizModel?> watchQuiz(String id) => _quizzes
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? BibleQuizModel.fromDoc(d) : null);

  /// Every quiz, newest first (staff list).
  Stream<List<BibleQuizModel>> watchQuizzes() => _quizzes.snapshots().map((s) {
    final l = s.docs.map(BibleQuizModel.fromDoc).toList();
    l.sort(
      (a, b) => (b.createdAt ?? DateTime.now()).compareTo(
        a.createdAt ?? DateTime.now(),
      ),
    );
    return l;
  });

  Future<BibleQuizKey?> getKey(String quizId) async {
    final d = await _keyRef(quizId).get();
    if (!d.exists) return null;
    final m = d.data()!;
    return BibleQuizKey(
      answers: BibleQuizAnswers.fromFirestore(m['answers']),
      code: (m['code'] ?? '').toString(),
    );
  }

  /// Deletes the quiz with its answer key and submissions. Points already
  /// credited to children are kept.
  Future<void> deleteQuiz(String quizId) async {
    final subs = await _submissions(quizId).get();
    final docs = [...subs.docs.map((d) => d.reference), _keyRef(quizId)];
    for (var i = 0; i < docs.length; i += 400) {
      final batch = _db.batch();
      for (final r in docs.skip(i).take(400)) {
        batch.delete(r);
      }
      await batch.commit();
    }
    await _quizzes.doc(quizId).delete();
  }

  // ---------------------------------------------------------- submissions

  Stream<List<BibleQuizSubmission>> watchSubmissions(String quizId) =>
      _submissions(quizId).snapshots().map((s) {
        final l = s.docs.map(BibleQuizSubmission.fromDoc).toList();
        l.sort(
          (a, b) => (a.submittedAt ?? DateTime.now()).compareTo(
            b.submittedAt ?? DateTime.now(),
          ),
        );
        return l;
      });

  Stream<BibleQuizSubmission?> watchMySubmission(String quizId, String uid) =>
      _submissions(quizId)
          .doc(uid)
          .snapshots()
          .map((d) => d.exists ? BibleQuizSubmission.fromDoc(d) : null);

  Future<BibleQuizSubmission?> getMySubmission(
    String quizId,
    String uid,
  ) async {
    final d = await _submissions(quizId).doc(uid).get();
    return d.exists ? BibleQuizSubmission.fromDoc(d) : null;
  }

  /// Supabase Edge Function that grades a submission on the server.
  static const String submitFunctionUrl = String.fromEnvironment(
    'SUPABASE_SUBMIT_BIBLE_QUIZ_URL',
    defaultValue:
        'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/submit-bible-quiz',
  );

  /// A child's single attempt. [code] comes from the scanned QR.
  ///
  /// Sent to the `submit-bible-quiz` Edge Function, which checks the code,
  /// that the quiz is open and meant for the child's class, grades it and
  /// credits the points instantly (the result shows up through
  /// [watchMySubmission]). If that function isn't deployed yet, falls back
  /// to a direct Firestore write that a servant's device grades later.
  Future<void> submit({
    required BibleQuizModel quiz,
    required UserModel user,
    required List<String> answers,
    required String code,
  }) async {
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null) throw const BibleQuizSubmitException('server');

    http.Response res;
    try {
      final token = await fbUser.getIdToken();
      res = await http
          .post(
            Uri.parse(submitFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'User-Agent': 'ChurchApp/1.0',
            },
            body: jsonEncode({
              'quizId': quiz.id,
              'code': code,
              'answers': answers,
            }),
          )
          .timeout(const Duration(seconds: 25));
    } catch (e) {
      debugPrint('submit-bible-quiz request failed: $e');
      throw const BibleQuizSubmitException('network');
    }

    Map<String, dynamic>? body;
    try {
      final d = jsonDecode(res.body);
      if (d is Map<String, dynamic>) body = d;
    } catch (_) {}

    if (res.statusCode == 200 && body?['success'] == true) return;

    // Our function always answers with a `success` field. A 404 without it
    // means the function itself isn't deployed — use the direct path.
    if (res.statusCode == 404 && body?.containsKey('success') != true) {
      debugPrint('submit-bible-quiz not deployed — direct submission');
      return _submitDirect(
        quiz: quiz,
        user: user,
        answers: answers,
        code: code,
      );
    }

    final reason = body?['error']?.toString() ?? 'server';
    debugPrint('submit-bible-quiz ${res.statusCode}: ${res.body}');
    throw BibleQuizSubmitException(reason);
  }

  /// Fallback: write the answers directly (the Firestore rules check the
  /// code, the class and that the quiz is open); graded by a staff device.
  Future<void> _submitDirect({
    required BibleQuizModel quiz,
    required UserModel user,
    required List<String> answers,
    required String code,
  }) async {
    try {
      await _submissions(quiz.id).doc(user.id).set({
        'name': user.fullName,
        'userClass': user.userClass,
        'userType': user.userType.code,
        'answers': answers,
        'code': code,
        'graded': false,
        'submittedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw BibleQuizSubmitException(
        e.code == 'permission-denied' ? 'wrong_code' : 'network',
      );
    }
  }

  // -------------------------------------------------------------- grading

  /// Grades one submission and credits the child's coupon points, exactly
  /// once. Returns true when this call did the grading.
  Future<bool> grade({
    required String quizId,
    required String uid,
    required String gradedBy,
  }) async {
    final subRef = _submissions(quizId).doc(uid);
    final quizRef = _quizzes.doc(quizId);
    final keyRef = _keyRef(quizId);
    final userRef = _db.collection('users').doc(uid);
    final txRef = _db
        .collection('pointsTransactions')
        .doc(rewardTxId(quizId, uid));

    return _db
        .runTransaction<bool>((tx) async {
          final sub = await tx.get(subRef);
          if (!sub.exists || sub.data()!['graded'] == true) return false;
          final quizSnap = await tx.get(quizRef);
          final keySnap = await tx.get(keyRef);
          if (!quizSnap.exists || !keySnap.exists) return false;
          final existingTx = await tx.get(txRef);
          final user = await tx.get(userRef);

          final quiz = BibleQuizModel.fromDoc(quizSnap);
          final key = BibleQuizAnswers.fromFirestore(
            keySnap.data()!['answers'],
          );
          final given = BibleQuizSubmission.fromDoc(sub).answers;
          var correct = 0;
          for (var i = 0; i < key.length; i++) {
            final type = i < quiz.questions.length
                ? quiz.questions[i].type
                : BibleQuizQuestionType.single;
            if (i < given.length &&
                BibleQuizAnswers.isCorrect(type, given[i], key[i])) {
              correct++;
            }
          }
          final isChild = sub.data()!['userType'] == 'CH';
          final points = isChild ? correct * quiz.pointsPerCorrect : 0;

          var credited = 0;
          if (points > 0 && !existingTx.exists && user.exists) {
            final current =
                (user.data()?['couponPoints'] as num?)?.toInt() ?? 0;
            final next = current + points;
            tx.update(userRef, {
              'couponPoints': next,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            tx.set(txRef, {
              'userId': uid,
              ...FamilyScope.fromUserData(user.data() ?? {}).stampFields,
              'points': points,
              'type': 'ADDITION',
              'reason':
                  'مسابقة درس الكتاب: ${quiz.title} '
                  '($correct من ${key.length})',
              'bibleQuizId': quizId,
              'adjustedBy': gradedBy,
              'previousBalance': current,
              'newBalance': next,
              'createdAt': FieldValue.serverTimestamp(),
            });
            credited = points;
          } else if (existingTx.exists) {
            credited = (existingTx.data()?['points'] as num?)?.toInt() ?? 0;
          }

          tx.update(subRef, {
            'graded': true,
            'correctCount': correct,
            'totalQuestions': key.length,
            'awardedPoints': credited,
            'correctAnswers': key,
            'gradedAt': FieldValue.serverTimestamp(),
            'gradedBy': gradedBy,
          });
          return true;
        })
        .timeout(const Duration(seconds: 10));
  }

  /// Grades every submission still waiting. Returns how many were graded.
  Future<int> gradeAllPending(String quizId, String gradedBy) async {
    final s = await _submissions(
      quizId,
    ).where('graded', isEqualTo: false).get();
    var n = 0;
    for (final d in s.docs) {
      try {
        if (await grade(quizId: quizId, uid: d.id, gradedBy: gradedBy)) n++;
      } catch (e) {
        debugPrint('Bible quiz grading failed for ${d.id}: $e');
      }
    }
    return n;
  }
}
