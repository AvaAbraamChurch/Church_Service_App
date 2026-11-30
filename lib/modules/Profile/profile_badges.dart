import 'package:flutter/material.dart';

/// What the child has done, gathered for the profile's «الأوسمة».
class ProfileStats {
  final int streakDays;
  final int chaptersRead;
  final int approvedHymns;
  final int coupons;

  /// Titles of the نجم الميلاد badges in `users/{uid}/badges`.
  final List<String> nogmBadges;

  const ProfileStats({
    this.streakDays = 0,
    this.chaptersRead = 0,
    this.approvedHymns = 0,
    this.coupons = 0,
    this.nogmBadges = const [],
  });
}

class ProfileBadge {
  final String title;
  final IconData icon;
  final bool unlocked;

  /// 0 when locked; higher levels for badges that grow (مواظب).
  final int level;

  /// e.g. «3 / 10 إصحاح» — what is left to unlock it.
  final String progressLabel;

  const ProfileBadge({
    required this.title,
    required this.icon,
    required this.unlocked,
    this.level = 0,
    this.progressLabel = '',
  });
}

ProfileBadge _goal(
  String title,
  IconData icon,
  int have,
  int need,
  String unit,
) => ProfileBadge(
  title: title,
  icon: icon,
  unlocked: have >= need,
  level: have >= need ? 1 : 0,
  progressLabel: '${have.clamp(0, need)} / $need $unit',
);

List<ProfileBadge> profileBadges(ProfileStats s) {
  final streakLevel = s.streakDays >= 30
      ? 3
      : s.streakDays >= 14
      ? 2
      : s.streakDays >= 7
      ? 1
      : 0;
  return [
    ProfileBadge(
      title: 'نجم الميلاد',
      icon: Icons.star_rounded,
      unlocked: s.nogmBadges.isNotEmpty,
      level: s.nogmBadges.length,
      progressLabel: s.nogmBadges.isEmpty
          ? 'كمّل مهام نجم الميلاد'
          : s.nogmBadges.join('، '),
    ),
    ProfileBadge(
      title: 'مواظب',
      icon: Icons.church_rounded,
      unlocked: streakLevel > 0,
      level: streakLevel,
      progressLabel: streakLevel == 0
          ? '${s.streakDays} / 7 أيام'
          : 'المستوى $streakLevel',
    ),
    _goal('بطل الإنجيل', Icons.menu_book_rounded, s.chaptersRead, 10, 'إصحاح'),
    _goal(
      'حافظ الألحان',
      Icons.music_note_rounded,
      s.approvedHymns,
      3,
      'ألحان',
    ),
    _goal('جامع الكوبونات', Icons.stars_rounded, s.coupons, 500, 'كوبون'),
  ];
}

int unlockedCount(List<ProfileBadge> b) => b.where((x) => x.unlocked).length;
