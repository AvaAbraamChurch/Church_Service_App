import 'package:shared_preferences/shared_preferences.dart';

/// On-device daily habits for the home screen: the open-the-app streak
/// («أيام التزام»), verse-memorisation steps and today's challenge tick.
/// Nothing here earns coupons — that stays with servants and the server.
class DailyProgressService {
  final Future<SharedPreferences> _prefs;
  final DateTime Function() _now;

  DailyProgressService({
    Future<SharedPreferences>? prefs,
    DateTime Function()? now,
  }) : _prefs = prefs ?? SharedPreferences.getInstance(),
       _now = now ?? DateTime.now;

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Records today's visit and returns the current streak (≥ 1).
  /// Yesterday → +1, today again → unchanged, a gap → back to 1.
  Future<int> touchStreak(String uid) async {
    final p = await _prefs;
    final today = _now();
    final todayKey = dayKey(today);
    final last = p.getString('streak_last_$uid');
    var count = p.getInt('streak_count_$uid') ?? 0;
    if (last == todayKey && count > 0) return count;
    final yesterday = dayKey(DateTime(today.year, today.month, today.day - 1));
    count = last == yesterday ? count + 1 : 1;
    await p.setString('streak_last_$uid', todayKey);
    await p.setInt('streak_count_$uid', count);
    return count;
  }

  /// Verse steps done (0..3): read it, memorised it, recited to a servant.
  Future<int> verseSteps(String uid, String lessonId) async =>
      (await _prefs).getInt('verse_${uid}_$lessonId') ?? 0;

  Future<void> setVerseSteps(String uid, String lessonId, int steps) async =>
      (await _prefs).setInt('verse_${uid}_$lessonId', steps.clamp(0, 3));

  Future<bool> challengeDone(String uid) async =>
      (await _prefs).getString('challenge_$uid') == dayKey(_now());

  Future<void> setChallengeDone(String uid, bool done) async {
    final p = await _prefs;
    if (done) {
      await p.setString('challenge_$uid', dayKey(_now()));
    } else {
      await p.remove('challenge_$uid');
    }
  }
}
