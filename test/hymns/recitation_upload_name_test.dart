import 'package:church/core/services/cloudinary_upload_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every recitation upload gets its own file name', () {
    final a = recitationFileName('c1', DateTime(2026, 12, 1, 15, 0, 0));
    final b = recitationFileName('c1', DateTime(2026, 12, 1, 15, 5, 0));
    expect(a, isNot(b));
    expect(a, startsWith('recitation_c1_'));
    expect(a, endsWith('.m4a'));
  });

  test('web recordings keep their webm extension', () {
    final n = recitationFileName('c1', DateTime(2026, 12, 1), ext: 'webm');
    expect(n, endsWith('.webm'));
    expect(n, startsWith('recitation_c1_'));
  });
}
