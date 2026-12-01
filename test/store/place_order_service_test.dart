import 'dart:convert';

import 'package:church/core/services/place_order_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

PlaceOrderService svc(int status, Map<String, dynamic> body,
        {void Function(http.Request)? onRequest}) =>
    PlaceOrderService(
      client: MockClient((req) async {
        onRequest?.call(req);
        return http.Response(jsonEncode(body), status,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
      idToken: () async => 'tok',
      url: 'https://fn/place-order',
    );

void main() {
  test('sends ids + quantities with the ID token, returns the order', () async {
    late http.Request sent;
    final r = await svc(200, {
      'success': true,
      'orderId': 'o1',
      'total': 90,
      'pointsCost': 90,
      'newBalance': 110,
    }, onRequest: (q) => sent = q).placeOrder(
      [const PlaceOrderLine('pen', 2)],
      notes: 'ن',
    );
    expect(sent.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(sent.body), {
      'items': [
        {'productId': 'pen', 'quantity': 2},
      ],
      'notes': 'ن',
    });
    expect(r.orderId, 'o1');
    expect(r.pointsCost, 90);
    expect(r.newBalance, 110);
  });

  Future<PlaceOrderException> failure(int status, Map<String, dynamic> b) async {
    try {
      await svc(status, b).placeOrder([const PlaceOrderLine('p', 1)]);
    } on PlaceOrderException catch (e) {
      return e;
    }
    fail('no exception');
  }

  test('server refusals become clear Arabic messages', () async {
    expect((await failure(409, {'error': 'insufficient_points', 'needed': 45, 'available': 10})).message,
        'ليس لديك نقاط كافية. تحتاج إلى 45 نقطة ولديك 10 نقطة');
    expect((await failure(409, {'error': 'monthly_limit', 'remaining': 0})).message,
        'لقد وصلت للحد الشهري (قطعتان). يمكنك الشراء مرة أخرى الشهر القادم.');
    expect((await failure(409, {'error': 'monthly_limit', 'remaining': 1})).message,
        'يمكنك شراء 1 قطعة فقط هذا الشهر.');
    expect((await failure(409, {'error': 'out_of_stock', 'title': 'قلم', 'available': 1})).message,
        'الكمية المتاحة من «قلم» 1 بس');
    expect((await failure(409, {'error': 'product_unavailable', 'title': 'قلم'})).message,
        '«قلم» مش متاح دلوقتي');
    expect((await failure(401, {'error': 'unauthorized'})).code, 'unauthorized');
    expect((await failure(500, {'error': 'server_error'})).message,
        'حصلت مشكلة في السيرفر، جرّب تاني');
  });
}
