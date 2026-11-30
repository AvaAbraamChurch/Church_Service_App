import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which celebrations the child has already seen, so the
/// badge-unlocked screen shows once per season.
abstract class NogmCelebrationStore {
  Future<bool> seen(String key);
  Future<void> markSeen(String key);
}

class PrefsCelebrationStore implements NogmCelebrationStore {
  const PrefsCelebrationStore();

  @override
  Future<bool> seen(String key) async =>
      (await SharedPreferences.getInstance()).getBool(key) ?? false;

  @override
  Future<void> markSeen(String key) async =>
      (await SharedPreferences.getInstance()).setBool(key, true);
}

class MemoryCelebrationStore implements NogmCelebrationStore {
  final Set<String> _seen = {};

  @override
  Future<bool> seen(String key) async => _seen.contains(key);

  @override
  Future<void> markSeen(String key) async => _seen.add(key);
}
