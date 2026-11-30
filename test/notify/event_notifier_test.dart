import 'dart:convert';

import 'package:church/core/services/event_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('sends only event + path with the caller ID token', () async {
    late http.Request seen;
    final n = EventNotifier(
      functionUrl: 'https://f/notify-event',
      idToken: () async => 'tok',
      client: MockClient((r) async {
        seen = r;
        return http.Response('{"success":true,"notified":1}', 200);
      }),
    );
    await n.send(NotifyEvent.messageSent, 'messages/m1');
    expect(seen.url.toString(), 'https://f/notify-event');
    expect(seen.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(seen.body), {
      'event': 'message.sent',
      'path': 'messages/m1',
    });
  });

  test('never throws: offline, server errors, signed out', () async {
    final failing = EventNotifier(
      functionUrl: 'https://f',
      idToken: () async => 'tok',
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    await failing.send(NotifyEvent.orderCreated, 'orders/o1');

    final denied = EventNotifier(
      functionUrl: 'https://f',
      idToken: () async => 'tok',
      client: MockClient(
        (_) async => http.Response('{"error":"forbidden"}', 403),
      ),
    );
    await denied.send(NotifyEvent.orderCreated, 'orders/o1');

    var called = false;
    final signedOut = EventNotifier(
      functionUrl: 'https://f',
      idToken: () async => null,
      client: MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      }),
    );
    await signedOut.send(NotifyEvent.orderCreated, 'orders/o1');
    expect(called, isFalse);
  });

  test('event names match the server', () {
    expect(NotifyEvent.values.map((e) => e.wire), [
      'message.sent',
      'groupMessage.sent',
      'recitation.submitted',
      'recitation.reviewed',
      'attendanceRequest.created',
      'attendanceRequest.reviewed',
      'order.created',
      'order.status',
      'lesson.published',
      'liturgy.created',
      'coupon.adjusted',
    ]);
  });
}
