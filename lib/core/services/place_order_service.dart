import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// One cart line: which product and how many. Prices are NOT sent — the
/// server reads them from the product.
class PlaceOrderLine {
  final String productId;
  final int quantity;
  const PlaceOrderLine(this.productId, this.quantity);
  Map<String, dynamic> toJson() => {
    'productId': productId,
    'quantity': quantity,
  };
}

class PlaceOrderResult {
  final String orderId;
  final double total;
  final int pointsCost;

  /// The buyer's coupons after paying (children only).
  final int? newBalance;
  const PlaceOrderResult({
    required this.orderId,
    required this.total,
    required this.pointsCost,
    this.newBalance,
  });
}

class PlaceOrderException implements Exception {
  final String code;
  final String message;
  const PlaceOrderException(this.code, this.message);
  @override
  String toString() => message;
}

/// Checkout through the `place-order` Edge Function, which creates the
/// order, deducts the child's coupons and lowers stock in one transaction
/// (the Firestore rules don't let a buyer do those writes).
class PlaceOrderService {
  final http.Client _client;
  final Future<String?> Function() _idToken;
  final String _url;

  PlaceOrderService({
    http.Client? client,
    Future<String?> Function()? idToken,
    String? url,
  }) : _client = client ?? http.Client(),
       _idToken =
           idToken ??
           (() async => FirebaseAuth.instance.currentUser?.getIdToken()),
       _url =
           url ??
           const String.fromEnvironment(
             'SUPABASE_PLACE_ORDER_URL',
             defaultValue:
                 'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/place-order',
           );

  Future<PlaceOrderResult> placeOrder(
    List<PlaceOrderLine> lines, {
    String? notes,
  }) async {
    final token = await _idToken();
    if (token == null) {
      throw const PlaceOrderException('unauthorized', 'يرجى تسجيل الدخول أولاً');
    }
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse(_url),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'items': [for (final l in lines) l.toJson()],
              if (notes != null && notes.trim().isNotEmpty) 'notes': notes,
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const PlaceOrderException(
        'timeout',
        'الطلب أخد وقت طويل. شوف «تتبع الطلبات» قبل ما تجرّب تاني',
      );
    } catch (_) {
      throw const PlaceOrderException(
        'network',
        'تعذّر الاتصال، تأكد من الإنترنت وجرّب تاني',
      );
    }

    Map<String, dynamic> body = const {};
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}

    if (res.statusCode == 200 && body['success'] == true) {
      return PlaceOrderResult(
        orderId: body['orderId'] as String,
        total: (body['total'] as num).toDouble(),
        pointsCost: (body['pointsCost'] as num? ?? 0).toInt(),
        newBalance: (body['newBalance'] as num?)?.toInt(),
      );
    }
    final code = body['error'] as String? ?? 'server_error';
    throw PlaceOrderException(code, _message(code, body));
  }

  static String _message(String code, Map<String, dynamic> b) {
    final title = b['title'] as String? ?? 'المنتج';
    switch (code) {
      case 'insufficient_points':
        return 'ليس لديك نقاط كافية. تحتاج إلى ${b['needed']} نقطة ولديك ${b['available']} نقطة';
      case 'monthly_limit':
        final remaining = (b['remaining'] as num? ?? 0).toInt();
        return remaining == 0
            ? 'لقد وصلت للحد الشهري (قطعتان). يمكنك الشراء مرة أخرى الشهر القادم.'
            : 'يمكنك شراء $remaining قطعة فقط هذا الشهر.';
      case 'out_of_stock':
        return 'الكمية المتاحة من «$title» ${b['available']} بس';
      case 'product_unavailable':
        return '«$title» مش متاح دلوقتي';
      case 'product_not_found':
        return 'منتج في السلة اتشال من المعرض';
      case 'empty_cart':
        return 'السلة فاضية';
      case 'unauthorized':
        return 'انتهت الجلسة، سجّل دخول تاني';
      case 'busy_try_again':
        return 'المعرض عليه ضغط دلوقتي، جرّب تاني بعد ثواني';
      default:
        return 'حصلت مشكلة في السيرفر، جرّب تاني';
    }
  }
}
