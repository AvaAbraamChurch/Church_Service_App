import 'package:church/core/services/supabase_password_reset_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('refuses to call the function without a signed-in admin token', () async {
    final s = SupabasePasswordResetService(
      functionUrl: 'https://example.invalid/admin-reset-password',
      idToken: () async => null,
    );
    expect(
      () => s.resetUserPassword(uid: 'u1'),
      throwsA(predicate((e) => e.toString().contains('تسجيل الدخول'))),
    );
  });

  test('defaults to the admin-reset-password function', () {
    final s = SupabasePasswordResetService(idToken: () async => 't');
    expect(s.functionUrl, endsWith('/admin-reset-password'));
  });
}
