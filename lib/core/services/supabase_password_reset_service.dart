// lib/core/services/supabase_password_reset_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show kDebugMode, kReleaseMode, debugPrint;
import 'package:http/http.dart' as http;

/// Resets a user's Firebase password through the `admin-reset-password`
/// Supabase Edge Function.
///
/// Security: the request carries the signed-in admin's **Firebase ID token**;
/// the function verifies it and checks the caller is a priest or `isAdmin`.
/// No shared API key is built into the app.
class SupabasePasswordResetService {
  final String functionUrl;
  final Duration timeout;

  /// Returns the caller's Firebase ID token (overridable in tests).
  final Future<String?> Function() idToken;

  SupabasePasswordResetService({
    String? functionUrl,
    Future<String?> Function()? idToken,
    this.timeout = const Duration(seconds: 30),
  }) : functionUrl = functionUrl ?? _resolveFunctionUrl(),
       idToken =
           idToken ?? (() async => FirebaseAuth.instance.currentUser?.getIdToken());

  static String _resolveFunctionUrl() {
    const fromDefine = String.fromEnvironment(
      'SUPABASE_FUNCTION_URL',
      defaultValue: '',
    );
    if (fromDefine.isNotEmpty) return fromDefine;
    return 'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/admin-reset-password';
  }

  /// Reset Firebase password via Supabase Edge Function
  ///
  /// Edge Function expects:
  /// - email OR uid (at least one required)
  /// - autoGenerate: true/false (default: true)
  /// - newPassword: optional custom password
  /// - fullName: optional (for logging)
  ///
  /// Returns: temporary password (generated or custom)
  ///
  /// The edge function must return the generated password to show it to admin.
  Future<String> resetUserPassword({
    String? email,
    String? uid,
    String? fullName,
    bool autoGenerate = true,
    String? newPassword,
  }) async {
    // Validate: require at least email OR uid
    if (email == null && uid == null) {
      throw ArgumentError('Either email or uid must be provided');
    }

    final token = await idToken();
    if (token == null || token.isEmpty) {
      throw Exception('يجب تسجيل الدخول كأدمن لإعادة تعيين كلمة السر');
    }

    try {
      debugPrint('🔄 Calling Edge Function: $functionUrl');

      final response = await http
          .post(
            Uri.parse(functionUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              if (email != null) 'email': email,
              if (uid != null) 'uid': uid,
              if (fullName != null) 'fullName': fullName,
              'autoGenerate': autoGenerate,
              if (newPassword != null) 'newPassword': newPassword,
            }),
          )
          .timeout(timeout);

      debugPrint('📡 Edge Function response: ${response.statusCode}');

      // Handle HTTP status codes
      if (response.statusCode == 401) {
        throw Exception('انتهت الجلسة، سجّل الدخول تاني');
      } else if (response.statusCode == 403) {
        throw Exception('الحساب ده مش أدمن — مش مسموح بإعادة تعيين كلمات السر');
      } else if (response.statusCode == 404) {
        throw Exception('User not found in Firebase Authentication');
      } else if (response.statusCode >= 500) {
        throw Exception('Edge Function server error: ${response.statusCode}');
      } else if (response.statusCode != 200) {
        throw Exception(
          'Unexpected response: ${response.statusCode} - ${response.body}',
        );
      }

      // Parse JSON response
      final Map<String, dynamic> responseData;
      try {
        responseData = jsonDecode(response.body) as Map<String, dynamic>;
        } catch (e) {
        throw Exception('Failed to parse response JSON: ${response.body}');
      }

      // Check for success flag
      if (responseData['success'] != true) {
        final errorMsg = responseData['error'] ?? 'Password reset failed';
        throw Exception('Edge Function error: $errorMsg');
      }

      final temporaryPassword = _extractReturnedPassword(responseData);
      if (temporaryPassword == null || temporaryPassword.isEmpty) {
        throw Exception(
          'Edge Function succeeded but did not return the generated password. '
          'Return `newPassword` (or `temporaryPassword`) in the response.',
        );
      }

      debugPrint('✅ Password reset successful (password returned)');
      return temporaryPassword;
    } on http.ClientException catch (e) {
      debugPrint('❌ Network error: $e');
      throw Exception('Network error: Check connection and function URL');
    } on TimeoutException catch (e) {
      debugPrint('❌ Timeout: $e');
      throw Exception('Request timed out after ${timeout.inSeconds} seconds');
    } catch (e) {
      debugPrint('❌ Unexpected error: $e');
      rethrow;
    }
  }

  String? _extractReturnedPassword(Map<String, dynamic> responseData) {
    final directValues = [
      responseData['newPassword'],
      responseData['temporaryPassword'],
      responseData['password'],
    ];

    for (final value in directValues) {
      if (value is String && value.isNotEmpty) return value;
    }

    final nested = responseData['data'];
    if (nested is Map) {
      final nestedValues = [
        nested['newPassword'],
        nested['temporaryPassword'],
        nested['password'],
      ];
      for (final value in nestedValues) {
        if (value is String && value.isNotEmpty) return value;
      }
    }

    return null;
  }

  /// Utility: Check if running in production mode
  bool get isProduction => kReleaseMode;

  /// Utility: Check if running in development mode
  bool get isDevelopment => kDebugMode;
}
