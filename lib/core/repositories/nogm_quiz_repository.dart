import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/bible/bible_quiz_model.dart';
import '../models/nogm/nogm_models.dart';
import '../models/user/user_model.dart';

/// Why a «نجم الميلاد» quiz call was refused. [code] is the server's reason
/// (quiz_not_found, quiz_closed, class_not_allowed, season_inactive,
/// family_incomplete, not_started, time_up, already_submitted,
/// wrong_answer_count, busy_try_again) or `network` / `server`.
class NogmQuizException implements Exception {
  final String code;
  const NogmQuizException(this.code);

  String get messageAr => switch (code) {
        'quiz_not_found' => 'المسابقة دي اتمسحت.',
        'quiz_closed' => 'المسابقة دي مش مفتوحة دلوقتي.',
        'class_not_allowed' => 'المسابقة دي مش لفصلك.',
        'season_inactive' => 'الموسم مش مفعّل دلوقتي.',
        'family_incomplete' =>
          'بيانات أسرتك ناقصة — كلّم الخادم عشان يكملها.',
        'not_started' => 'لازم تدوس «ابدأ» الأول.',
        'time_up' => 'الوقت خلص قبل ما نستلم إجاباتك.',
        'already_submitted' => 'إنت حليت المسابقة دي قبل كده.',
        'wrong_answer_count' => 'عدد الإجابات مش مظبوط، جرّب تاني.',
        'busy_try_again' => 'السيرفر مشغول، جرّب تاني بعد لحظة.',
        'network' => 'تعذر الاتصال، تحقق من الإنترنت وجرّب تاني',
        _ => 'حصلت مشكلة، جرّب تاني',
      };

  @override
  String toString() => 'NogmQuizException($code)';
}

/// Answer of the `start` action. All times are server milliseconds.
class NogmQuizStart {
  final int startedAt;
  final int deadlineMs;
  final int serverNowMs;
  const NogmQuizStart({
    required this.startedAt,
    required this.deadlineMs,
    required this.serverNowMs,
  });

  /// Time left, measured on the server's clock (never the device's).
  Duration get remaining => Duration(milliseconds: deadlineMs - serverNowMs);
}

/// Answer of the `submit` action.
class NogmQuizResult {
  final int correctCount;
  final int total;
  final int starsAwarded;
  final int couponsAwarded;
  final bool firstSolver;
  final bool starReached;
  final List<String> correctAnswers;
  const NogmQuizResult({
    required this.correctCount,
    required this.total,
    required this.starsAwarded,
    required this.couponsAwarded,
    required this.firstSolver,
    required this.starReached,
    required this.correctAnswers,
  });
}

/// Quizzes of «نجم الميلاد»: staff create/edit them in Firestore; children
/// play through the `nogm-quiz` Edge Function (server timer, grading and
/// first-solver bonus — there is deliberately no direct-Firestore fallback).
class NogmQuizRepository {
  final FirebaseFirestore _db;
  final http.Client _client;
  final Future<String?> Function() _token;

  NogmQuizRepository({
    FirebaseFirestore? firestore,
    http.Client? client,
    Future<String?> Function()? tokenProvider,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _client = client ?? http.Client(),
        _token = tokenProvider ??
            (() async => FirebaseAuth.instance.currentUser?.getIdToken());

  static const String functionUrl = String.fromEnvironment(
    'SUPABASE_NOGM_QUIZ_URL',
    defaultValue:
        'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/nogm-quiz',
  );

  CollectionReference<Map<String, dynamic>> get _quizzes =>
      _db.collection('nogmQuizzes');
  DocumentReference<Map<String, dynamic>> _keyRef(String id) =>
      _quizzes.doc(id).collection('private').doc('key');

  Map<String, dynamic> _fields({
    required String seasonId,
    required int week,
    required String title,
    required List<String> targetClasses,
    required List<BibleQuizQuestion> questions,
    required DateTime opensAt,
    required DateTime closesAt,
    required int durationSec,
    required int baseStars,
    required int baseCoupons,
    required int firstBonusPercent,
  }) =>
      {
        'seasonId': seasonId,
        'week': week,
        'title': title,
        'targetClasses': targetClasses,
        'questions': [for (final q in questions) q.toMap()],
        'opensAt': Timestamp.fromDate(opensAt),
        'closesAt': Timestamp.fromDate(closesAt),
        'durationSec': durationSec,
        'baseStars': baseStars,
        'baseCoupons': baseCoupons,
        'firstBonusPercent': firstBonusPercent,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  /// Creates a quiz; the answers go to `private/key` (staff only) in the same
  /// batch, so the quiz is never readable without its key being protected.
  Future<String> createQuiz({
    required UserModel host,
    required String seasonId,
    required int week,
    required String title,
    required List<String> targetClasses,
    required List<BibleQuizQuestion> questions,
    required List<String> answers,
    required DateTime opensAt,
    required DateTime closesAt,
    required int durationSec,
    required int baseStars,
    required int baseCoupons,
    required int firstBonusPercent,
  }) async {
    final ref = _quizzes.doc();
    final batch = _db.batch();
    batch.set(ref, {
      ..._fields(
        seasonId: seasonId,
        week: week,
        title: title,
        targetClasses: targetClasses,
        questions: questions,
        opensAt: opensAt,
        closesAt: closesAt,
        durationSec: durationSec,
        baseStars: baseStars,
        baseCoupons: baseCoupons,
        firstBonusPercent: firstBonusPercent,
      ),
      'createdBy': host.id,
      'createdByName': host.fullName,
      'firstSolverUid': '',
      'firstSolverName': '',
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_keyRef(ref.id), {'answers': answers});
    await batch.commit();
    return ref.id;
  }

  Future<void> updateQuiz({
    required String quizId,
    required String seasonId,
    required int week,
    required String title,
    required List<String> targetClasses,
    required List<BibleQuizQuestion> questions,
    required List<String> answers,
    required DateTime opensAt,
    required DateTime closesAt,
    required int durationSec,
    required int baseStars,
    required int baseCoupons,
    required int firstBonusPercent,
  }) async {
    final batch = _db.batch();
    batch.update(
        _quizzes.doc(quizId),
        _fields(
          seasonId: seasonId,
          week: week,
          title: title,
          targetClasses: targetClasses,
          questions: questions,
          opensAt: opensAt,
          closesAt: closesAt,
          durationSec: durationSec,
          baseStars: baseStars,
          baseCoupons: baseCoupons,
          firstBonusPercent: firstBonusPercent,
        ));
    batch.set(_keyRef(quizId), {'answers': answers}, SetOptions(merge: true));
    await batch.commit();
  }

  /// Deletes the quiz with its key and attempts. Stars and coupons already
  /// given stay in the children's progress.
  Future<void> deleteQuiz(String quizId) async {
    final attempts = await _quizzes.doc(quizId).collection('attempts').get();
    final refs = [...attempts.docs.map((d) => d.reference), _keyRef(quizId)];
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      for (final r in refs.skip(i).take(400)) {
        batch.delete(r);
      }
      await batch.commit();
    }
    await _quizzes.doc(quizId).delete();
  }

  Stream<List<NogmQuizModel>> watchQuizzes(String seasonId) => _quizzes
      .where('seasonId', isEqualTo: seasonId)
      .snapshots()
      .map((s) => s.docs.map(NogmQuizModel.fromDoc).toList()
        ..sort((a, b) => a.week.compareTo(b.week)));

  Stream<NogmQuizAttempt?> watchMyAttempt(String quizId, String uid) =>
      _quizzes
          .doc(quizId)
          .collection('attempts')
          .doc(uid)
          .snapshots()
          .map((d) => d.exists ? NogmQuizAttempt.fromDoc(d) : null);

  /// The answer key (staff only; used by the editor).
  Future<List<String>> getAnswers(String quizId) async {
    final d = await _keyRef(quizId).get();
    return BibleQuizAnswers.fromFirestore(d.data()?['answers']);
  }

  // ---------------------------------------------------------------- play

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    final token = await _token();
    if (token == null) throw const NogmQuizException('server');
    http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse(functionUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'User-Agent': 'ChurchApp/1.0',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
    } catch (e) {
      debugPrint('nogm-quiz request failed: $e');
      throw const NogmQuizException('network');
    }
    Map<String, dynamic>? json;
    try {
      final d = jsonDecode(res.body);
      if (d is Map) json = Map<String, dynamic>.from(d);
    } catch (_) {}
    if (json == null) throw const NogmQuizException('server');
    if (res.statusCode >= 200 && res.statusCode < 300 && json['success'] == true) {
      return json;
    }
    throw NogmQuizException((json['error'] ?? 'server').toString());
  }

  int _i(Object? v) => (v as num?)?.toInt() ?? 0;

  /// Starts (or resumes) the attempt. The timer is the server's.
  Future<NogmQuizStart> start(String quizId) async {
    final j = await _call({'action': 'start', 'quizId': quizId});
    return NogmQuizStart(
      startedAt: _i(j['startedAt']),
      deadlineMs: _i(j['deadlineMs']),
      serverNowMs: _i(j['serverNowMs']),
    );
  }

  Future<NogmQuizResult> submit(String quizId, List<String> answers) async {
    final j = await _call(
        {'action': 'submit', 'quizId': quizId, 'answers': answers});
    return NogmQuizResult(
      correctCount: _i(j['correctCount']),
      total: _i(j['total']),
      starsAwarded: _i(j['starsAwarded']),
      couponsAwarded: _i(j['couponsAwarded']),
      firstSolver: j['firstSolver'] == true,
      starReached: j['starReached'] == true,
      correctAnswers: [
        for (final a in (j['correctAnswers'] as List?) ?? const []) a.toString(),
      ],
    );
  }
}
