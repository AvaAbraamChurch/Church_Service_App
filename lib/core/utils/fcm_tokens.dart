/// Extracts the FCM tokens from a `users/{id}` document map.
///
/// Union of `fcmTokens` (array) and `fcmToken`; only when that is empty does it
/// fall back to the legacy `fcm_token` field.
List<String> tokensFromUserData(Map<String, dynamic> data) {
  final tokens = <String>{};
  final arr = data['fcmTokens'];
  if (arr is List) {
    tokens.addAll(arr.whereType<String>().where((t) => t.isNotEmpty));
  }
  final single = data['fcmToken'];
  if (single is String && single.isNotEmpty) tokens.add(single);
  if (tokens.isEmpty) {
    final legacy = data['fcm_token'];
    if (legacy is String && legacy.isNotEmpty) tokens.add(legacy);
  }
  return tokens.toList();
}
