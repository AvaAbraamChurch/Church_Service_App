import 'package:church/modules/Profile/profile_badges.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nothing done yet: every badge locked with its goal', () {
    final b = profileBadges(const ProfileStats());
    expect(b.map((x) => x.title), [
      'نجم الميلاد',
      'مواظب',
      'بطل الإنجيل',
      'حافظ الألحان',
      'جامع الكوبونات',
    ]);
    expect(b.every((x) => !x.unlocked), isTrue);
    expect(b[2].progressLabel, '0 / 10 إصحاح');
  });

  test('earned badges unlock, with levels', () {
    final b = profileBadges(
      const ProfileStats(
        streakDays: 30,
        chaptersRead: 12,
        approvedHymns: 2,
        coupons: 500,
        nogmBadges: ['نجمة كيهك'],
      ),
    );
    final byTitle = {for (final x in b) x.title: x};
    expect(byTitle['نجم الميلاد']!.unlocked, isTrue);
    expect(byTitle['مواظب']!.level, 3);
    expect(byTitle['بطل الإنجيل']!.unlocked, isTrue);
    expect(byTitle['حافظ الألحان']!.unlocked, isFalse);
    expect(byTitle['حافظ الألحان']!.progressLabel, '2 / 3 ألحان');
    expect(byTitle['جامع الكوبونات']!.unlocked, isTrue);
    expect(unlockedCount(b), 4);
  });

  test('levels: 7, 14, 30 days', () {
    int lvl(int d) => profileBadges(ProfileStats(streakDays: d))[1].level;
    expect([lvl(6), lvl(7), lvl(14), lvl(30)], [0, 1, 2, 3]);
  });
}
