import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/curriculum/weekly_lesson_model.dart';

/// Calls the `generate-lesson-draft` Supabase Edge Function to turn a class's
/// curriculum PDF into an editable draft [WeeklyLessonModel] via Gemini.
///
/// The Edge Function itself verifies the caller's Firebase ID token and
/// checks (via Firestore) that the caller is a servant/super-servant/priest
/// whose `curriculumClasses` includes the requested class — this service
/// just attaches that token, it does not do any authorization itself.
class LessonAiService {
  final String functionUrl;
  final Duration timeout;
  final http.Client _httpClient;

  LessonAiService({String? functionUrl, this.timeout = const Duration(seconds: 90), http.Client? httpClient})
    : functionUrl = functionUrl ?? _resolveFunctionUrl(),
      _httpClient = httpClient ?? http.Client();

  static String _resolveFunctionUrl() {
    const fromDefine = String.fromEnvironment(
      'SUPABASE_GENERATE_LESSON_DRAFT_URL',
      defaultValue: '',
    );
    if (fromDefine.isNotEmpty) return fromDefine;

    // Platform.environment is dart:io only — it throws on web.
    if (!kIsWeb) {
      final fromProcess =
          Platform.environment['SUPABASE_GENERATE_LESSON_DRAFT_URL'];
      if (fromProcess != null && fromProcess.isNotEmpty) return fromProcess;
    }

    // Same Supabase project as the other edge functions in this app
    // (see SupabaseEndAllGamesService) — update if the project changes.
    return 'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/generate-lesson-draft';
  }

  /// Generates a draft lesson for [className] from the PDF at [pdfUrl].
  ///
  /// Throws if the user isn't signed in, the request fails, or the caller
  /// isn't authorized (the Edge Function returns 401/403 for that — the
  /// error message surfaces the server's reason so the UI can show it).
  Future<WeeklyLessonModel> generateDraft({
    required String pdfUrl,
    required String className,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('يجب تسجيل الدخول لاستخدام هذه الميزة');
    }

    final idToken = await user.getIdToken();

    final response = await _httpClient
        .post(
          Uri.parse(functionUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
            'User-Agent': 'ChurchApp/1.0',
          },
          body: jsonEncode({'pdfUrl': pdfUrl, 'className': className}),
        )
        .timeout(timeout);

    if (response.statusCode == 401) {
      throw Exception('انتهت صلاحية الجلسة، يرجى تسجيل الدخول مرة أخرى');
    } else if (response.statusCode == 403) {
      throw Exception('غير مصرح لك بإنشاء منهج لهذا الفصل');
    } else if (response.statusCode >= 500) {
      throw Exception('حدث خطأ في خادم الذكاء الاصطناعي، حاول مرة أخرى');
    } else if (response.statusCode != 200) {
      throw Exception(
        'استجابة غير متوقعة: ${response.statusCode} - ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('صيغة استجابة غير صالحة');
    }

    if (decoded['success'] != true || decoded['lesson'] == null) {
      final errorMsg = decoded['error']?.toString() ?? 'فشل إنشاء المسودة';
      throw Exception(errorMsg);
    }

    final lessonJson = Map<String, dynamic>.from(
      decoded['lesson'] as Map<String, dynamic>,
    );
    // The draft has no Firestore id yet, and always starts as an
    // AI-generated draft awaiting the servant's review.
    lessonJson['status'] = WeeklyLessonStatus.draft.key;
    lessonJson['generatedByAI'] = true;
    lessonJson['className'] = className;
    lessonJson['sourcePdfUrl'] = pdfUrl;
    lessonJson['createdBy'] = user.uid;

    return WeeklyLessonModel.fromJson(lessonJson);
  }
}
