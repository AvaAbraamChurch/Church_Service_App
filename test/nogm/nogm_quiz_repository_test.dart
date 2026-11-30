import 'dart:convert';

import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_quiz_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

UserModel get _host => UserModel.fromMap(
    {'fullName': 'Host', 'userType': 'PR', 'userClass': '', 'gender': 'M'},
    id: 'pr1');

const _q = BibleQuizQuestion(text: 'س؟', options: ['أ', 'ب']);

void main() {
  late FakeFirebaseFirestore fs;

  NogmQuizRepository repoWith(MockClientHandler h) => NogmQuizRepository(
      firestore: fs,
      client: MockClient(h),
      tokenProvider: () async => 'tok');

  Future<String> create(NogmQuizRepository r, {String season = '2026', int week = 1}) =>
      r.createQuiz(
        host: _host,
        seasonId: season,
        week: week,
        title: 'أسبوع $week',
        targetClasses: ['X'],
        questions: [_q, _q],
        answers: ['0', '1'],
        opensAt: DateTime(2026, 12, 1),
        closesAt: DateTime(2026, 12, 8),
        durationSec: 90,
        baseStars: 20,
        baseCoupons: 10,
        firstBonusPercent: 20,
      );

  setUp(() => fs = FakeFirebaseFirestore());

  test('createQuiz keeps answers out of the quiz doc, in private/key',
      () async {
    final r = repoWith((_) async => http.Response('{}', 200));
    final id = await create(r);
    final doc = (await fs.collection('nogmQuizzes').doc(id).get()).data()!;
    expect(doc.containsKey('answers'), isFalse);
    expect(doc.containsKey('code'), isFalse);
    expect(doc['seasonId'], '2026');
    expect(doc['week'], 1);
    expect(doc['durationSec'], 90);
    expect(doc['baseStars'], 20);
    expect(doc['firstBonusPercent'], 20);
    expect((doc['questions'] as List).length, 2);
    final key = await fs
        .collection('nogmQuizzes')
        .doc(id)
        .collection('private')
        .doc('key')
        .get();
    expect(key['answers'], ['0', '1']);
  });

  test('watchQuizzes filters by season and sorts by week', () async {
    final r = repoWith((_) async => http.Response('{}', 200));
    await create(r, week: 3);
    await create(r, week: 1);
    await create(r, season: '2025', week: 2);
    final list = await r.watchQuizzes('2026').first;
    expect(list.map((e) => e.week), [1, 3]);
    expect(list.first.maxStars, 24); // 20 + 20% first-solver bonus
    expect(list.first.questions.length, 2);
  });

  test('updateQuiz and deleteQuiz', () async {
    final r = repoWith((_) async => http.Response('{}', 200));
    final id = await create(r);
    await fs
        .collection('nogmQuizzes')
        .doc(id)
        .collection('attempts')
        .doc('c1')
        .set({'submitted': true});
    await r.updateQuiz(
      quizId: id,
      seasonId: '2026',
      week: 1,
      title: 'جديد',
      targetClasses: ['X', 'Y'],
      questions: [_q],
      answers: ['1'],
      opensAt: DateTime(2026, 12, 1),
      closesAt: DateTime(2026, 12, 8),
      durationSec: 60,
      baseStars: 10,
      baseCoupons: 5,
      firstBonusPercent: 10,
    );
    expect((await fs.collection('nogmQuizzes').doc(id).get())['title'], 'جديد');
    expect(
        (await fs
            .collection('nogmQuizzes')
            .doc(id)
            .collection('private')
            .doc('key')
            .get())['answers'],
        ['1']);
    await r.deleteQuiz(id);
    expect((await fs.collection('nogmQuizzes').doc(id).get()).exists, isFalse);
    expect((await fs.collection('nogmQuizzes').doc(id).collection('attempts').get()).docs,
        isEmpty);
  });

  test('watchMyAttempt maps the attempt doc', () async {
    final r = repoWith((_) async => http.Response('{}', 200));
    expect(await r.watchMyAttempt('q1', 'c1').first, isNull);
    await fs.collection('nogmQuizzes').doc('q1').collection('attempts').doc('c1').set({
      'startedAtMs': 1000,
      'submitted': true,
      'correctCount': 2,
      'totalQuestions': 2,
      'starsAwarded': 24,
      'couponsAwarded': 12,
      'firstSolver': true,
    });
    final a = (await r.watchMyAttempt('q1', 'c1').first)!;
    expect(a.submitted, isTrue);
    expect(a.starsAwarded, 24);
    expect(a.firstSolver, isTrue);
    expect(a.startedAtMs, 1000);
  });

  test('start parses the server timing and sends action+quizId+token',
      () async {
    late http.Request seen;
    final r = repoWith((req) async {
      seen = req;
      return http.Response(
          jsonEncode({
            'success': true,
            'startedAt': 5000,
            'deadlineMs': 95000,
            'serverNowMs': 5200,
          }),
          200);
    });
    final s = await r.start('q1');
    expect((s.startedAt, s.deadlineMs, s.serverNowMs), (5000, 95000, 5200));
    expect(s.remaining, const Duration(milliseconds: 89800));
    expect(jsonDecode(seen.body), {'action': 'start', 'quizId': 'q1'});
    expect(seen.headers['Authorization'], 'Bearer tok');
  });

  test('submit parses the result', () async {
    late http.Request seen;
    final r = repoWith((req) async {
      seen = req;
      return http.Response(
          jsonEncode({
            'success': true,
            'correctCount': 2,
            'total': 2,
            'starsAwarded': 24,
            'couponsAwarded': 12,
            'firstSolver': true,
            'starReached': false,
            'correctAnswers': ['0', '1'],
          }),
          200);
    });
    final res = await r.submit('q1', ['0', '1']);
    expect(res.correctCount, 2);
    expect(res.starsAwarded, 24);
    expect(res.couponsAwarded, 12);
    expect(res.firstSolver, isTrue);
    expect(res.starReached, isFalse);
    expect(res.correctAnswers, ['0', '1']);
    expect(jsonDecode(seen.body),
        {'action': 'submit', 'quizId': 'q1', 'answers': ['0', '1']});
  });

  test('server errors become NogmQuizException with the code', () async {
    for (final c in [
      (409, 'already_submitted'),
      (403, 'time_up'),
      (409, 'not_started'),
      (403, 'quiz_closed'),
      (403, 'class_not_allowed'),
      (403, 'season_inactive'),
      (403, 'family_incomplete'),
      (404, 'quiz_not_found'),
      (400, 'wrong_answer_count'),
    ]) {
      final r = repoWith((_) async =>
          http.Response(jsonEncode({'success': false, 'error': c.$2}), c.$1));
      await expectLater(
        r.submit('q1', ['0']),
        throwsA(isA<NogmQuizException>().having((e) => e.code, 'code', c.$2)),
        reason: c.$2,
      );
      expect(NogmQuizException(c.$2).messageAr, isNot(NogmQuizException('zzz').messageAr),
          reason: 'Arabic text for ${c.$2}');
    }
  });

  test('network failure → code network; garbage body → server', () async {
    var r = repoWith((_) async => throw http.ClientException('down'));
    await expectLater(r.start('q1'),
        throwsA(isA<NogmQuizException>().having((e) => e.code, 'code', 'network')));
    r = repoWith((_) async => http.Response('<html>', 502));
    await expectLater(r.start('q1'),
        throwsA(isA<NogmQuizException>().having((e) => e.code, 'code', 'server')));
  });
}
