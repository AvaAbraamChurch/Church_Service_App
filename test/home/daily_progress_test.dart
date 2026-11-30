import 'package:church/core/models/home/home_content.dart';
import 'package:church/core/services/daily_progress_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  DailyProgressService at(DateTime d) => DailyProgressService(now: () => d);

  test(
    'streak: first day 1, same day stays, next day +1, gap resets',
    () async {
      expect(await at(DateTime(2026, 12, 1, 9)).touchStreak('u'), 1);
      expect(await at(DateTime(2026, 12, 1, 22)).touchStreak('u'), 1);
      expect(await at(DateTime(2026, 12, 2, 8)).touchStreak('u'), 2);
      expect(await at(DateTime(2026, 12, 3, 8)).touchStreak('u'), 3);
      expect(await at(DateTime(2026, 12, 6, 8)).touchStreak('u'), 1);
    },
  );

  test('streak crosses a month boundary', () async {
    expect(await at(DateTime(2026, 11, 30)).touchStreak('u'), 1);
    expect(await at(DateTime(2026, 12, 1)).touchStreak('u'), 2);
  });

  test('streaks are per user', () async {
    await at(DateTime(2026, 12, 1)).touchStreak('a');
    expect(await at(DateTime(2026, 12, 2)).touchStreak('a'), 2);
    expect(await at(DateTime(2026, 12, 2)).touchStreak('b'), 1);
  });

  test('verse steps clamp to 0..3 and challenge resets next day', () async {
    final s = at(DateTime(2026, 12, 1));
    await s.setVerseSteps('u', 'L1', 7);
    expect(await s.verseSteps('u', 'L1'), 3);
    await s.setChallengeDone('u', true);
    expect(await s.challengeDone('u'), isTrue);
    expect(await at(DateTime(2026, 12, 2)).challengeDone('u'), isFalse);
  });

  test('home content round-trips through settings/homeContent', () async {
    final fs = FakeFirebaseFirestore();
    final repo = HomeContentRepository(firestore: fs);
    expect((await repo.watch().first).isEmpty, isTrue);
    await repo.save(
      const HomeContent(
        todayNote: ' نياحة ',
        dailyChallenge: 'صلّ',
        hymnOfWeekId: 'h1',
      ),
      updatedBy: 'sv1',
    );
    final c = await repo.watch().first;
    expect(c.todayNote, 'نياحة');
    expect(c.hymnOfWeekId, 'h1');
  });
}
