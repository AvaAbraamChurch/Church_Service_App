import 'package:shared_preferences/shared_preferences.dart';

import '../models/competitions/competition_model.dart';
import '../models/curriculum/weekly_lesson_model.dart';

/// On-device progress through the weekly lessons: opened (read) and the best
/// practice-quiz score. Practice only — no coupons are awarded from here.
class LessonProgressService {
  final Future<SharedPreferences> _prefs;
  LessonProgressService({Future<SharedPreferences>? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance();

  Future<void> markRead(String uid, String lessonId) async =>
      (await _prefs).setBool('lesson_read_${uid}_$lessonId', true);

  Future<void> saveQuiz(String uid, String lessonId, int correct) async {
    final p = await _prefs;
    final key = 'lesson_quiz_${uid}_$lessonId';
    final best = p.getInt(key);
    if (best == null || correct > best) await p.setInt(key, correct);
  }

  Future<LessonProgress> progressOf(String uid, WeeklyLessonModel l) async {
    final p = await _prefs;
    final id = l.id ?? '';
    return LessonProgress(
      read: p.getBool('lesson_read_${uid}_$id') ?? false,
      bestScore: p.getInt('lesson_quiz_${uid}_$id'),
      quizSize: l.quiz.length,
    );
  }
}

class LessonProgress {
  final bool read;
  final int? bestScore;
  final int quizSize;
  const LessonProgress({this.read = false, this.bestScore, this.quizSize = 0});

  bool get quizDone => bestScore != null;

  /// 0..1 — reading is half (or all, when there is no quiz), the quiz the rest.
  double get fraction {
    if (quizSize == 0) return read ? 1 : 0;
    return (read ? 0.5 : 0) + (quizDone ? 0.5 : 0);
  }

  bool get complete => fraction >= 1;
}

/// Whether [picked] answers [q] correctly. Single choice / true-false /
/// image questions need the one correct id; multiple choice needs exactly the
/// correct set.
bool isAnswerCorrect(QuestionModel q, Set<String> picked) {
  if (q.type == QuestionType.multipleChoice) {
    final want = (q.correctAnswerIds ?? const <String>[]).toSet();
    return want.isNotEmpty &&
        picked.length == want.length &&
        picked.containsAll(want);
  }
  final id = q.correctAnswerId;
  return id != null && picked.length == 1 && picked.first == id;
}

int gradeQuiz(List<QuestionModel> quiz, Map<int, Set<String>> answers) {
  var n = 0;
  for (var i = 0; i < quiz.length; i++) {
    if (isAnswerCorrect(quiz[i], answers[i] ?? const {})) n++;
  }
  return n;
}

/// Rough reading time for children (~120 words a minute), at least 1.
int readingMinutes(String text) {
  final words = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final m = (words.length / 120).ceil();
  return m < 1 ? 1 : m;
}
