import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Things that notify someone else (see supabase/functions/notify-event).
enum NotifyEvent {
  messageSent('message.sent'),
  groupMessageSent('groupMessage.sent'),
  recitationSubmitted('recitation.submitted'),
  recitationReviewed('recitation.reviewed'),
  attendanceRequestCreated('attendanceRequest.created'),
  attendanceRequestReviewed('attendanceRequest.reviewed'),
  orderCreated('order.created'),
  orderStatus('order.status'),
  lessonPublished('lesson.published'),
  liturgyCreated('liturgy.created'),
  couponAdjusted('coupon.adjusted');

  const NotifyEvent(this.wire);
  final String wire;
}

/// Tells the `notify-event` function "I just did [event] to [path]".
///
/// The server checks the caller really did it and decides who is notified and
/// what they read, so the app holds no key. Sending is best-effort: it never
/// throws and never blocks the action that triggered it.
class EventNotifier {
  EventNotifier({
    String? functionUrl,
    Future<String?> Function()? idToken,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : functionUrl = functionUrl ?? _defaultUrl,
       _idToken =
           idToken ??
           (() async => FirebaseAuth.instance.currentUser?.getIdToken()),
       _client = client;

  static const _defaultUrl = String.fromEnvironment(
    'NOTIFY_EVENT_URL',
    defaultValue:
        'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/notify-event',
  );

  /// Shared instance used by repositories.
  static EventNotifier instance = EventNotifier();

  final String functionUrl;
  final Duration timeout;
  final Future<String?> Function() _idToken;
  final http.Client? _client;

  Future<void> send(NotifyEvent event, String path) async {
    try {
      final token = await _idToken();
      if (token == null || token.isEmpty) return;
      final body = jsonEncode({'event': event.wire, 'path': path});
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };
      final uri = Uri.parse(functionUrl);
      final res =
          await (_client != null
                  ? _client.post(uri, headers: headers, body: body)
                  : http.post(uri, headers: headers, body: body))
              .timeout(timeout);
      if (res.statusCode != 200) {
        debugPrint(
          'notify-event ${event.wire} → ${res.statusCode} ${res.body}',
        );
      }
    } catch (e) {
      debugPrint('notify-event ${event.wire} failed: $e');
    }
  }

  /// Fire-and-forget form of [send].
  void fire(NotifyEvent event, String path) => unawaited(send(event, path));
}
