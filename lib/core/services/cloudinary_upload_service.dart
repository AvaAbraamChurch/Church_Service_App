import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

/// Uploads images to Cloudinary using an unsigned upload preset.
class CloudinaryUploadService {
  static const int _maxFileSizeInBytes = 5 * 1024 * 1024;
  static const int _maxPdfSizeInBytes = 20 * 1024 * 1024;
  static const Duration _uploadTimeout = Duration(seconds: 30);
  // PDFs can take longer to upload than a compressed image.
  static const Duration _pdfUploadTimeout = Duration(seconds: 60);
  // Audio/video hymn files are larger and slower to upload than images/PDFs.
  static const int _maxMediaSizeInBytes = 100 * 1024 * 1024;
  static const Duration _mediaUploadTimeout = Duration(minutes: 5);

  final ImagePicker _picker;
  final http.Client _httpClient;

  CloudinaryUploadService({ImagePicker? picker, http.Client? httpClient})
    : _picker = picker ?? ImagePicker(),
      _httpClient = httpClient ?? http.Client();

  String get _cloudName =>
      const String.fromEnvironment('CLOUDINARY_CLOUD_NAME');
  String get _uploadPreset =>
      const String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET');
  String get _folder => const String.fromEnvironment(
    'CLOUDINARY_UPLOAD_FOLDER',
    defaultValue: 'church_store',
  );

  bool get isConfigured => _cloudName.isNotEmpty && _uploadPreset.isNotEmpty;

  String get _baseFolder => _folder.trim();

  // ── Pickers ───────────────────────────────────────────────────────────────

  Future<XFile?> pickImageFromGallery() {
    return _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
  }

  /// Pick a profile image: smaller dimensions, higher compression than product images.
  Future<XFile?> pickProfileImage() {
    return _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 75,
    );
  }

  // ── Upload helpers ────────────────────────────────────────────────────────

  Future<String> uploadProductImage(XFile image) async {
    return _uploadImageBytes(
      bytes: await image.readAsBytes(),
      filename: image.name.isEmpty ? 'product_image.jpg' : image.name,
      folder: _baseFolder,
    );
  }

  /// Upload an image attached to a sent notification.
  Future<String> uploadNotificationImage(XFile image) async {
    return _uploadImageBytes(
      bytes: await image.readAsBytes(),
      filename: image.name.isEmpty ? 'notification_image.jpg' : image.name,
      folder: '$_baseFolder/notifications',
    );
  }

  Future<String> uploadCompetitionImage(File imageFile) {
    final imageName = imageFile.path.split(Platform.pathSeparator).last;
    return uploadImageFile(
      imageFile,
      folder: '$_baseFolder/competitions',
      fileName: imageName.isEmpty ? 'competition_image.jpg' : imageName,
    );
  }

  /// Upload a game cover image.
  ///
  /// [gameId] is used as the stable public ID so re-uploading a cover for the
  /// same game overwrites the previous file instead of orphaning it.
  Future<String> uploadGameCoverImage(File imageFile, String gameId) {
    return _uploadImageBytes(
      bytes: imageFile.readAsBytesSync(),
      filename: 'game_cover_$gameId.jpg',
      folder: '$_baseFolder/game_covers',
      publicId: 'game_covers/game_cover_$gameId',
    );
  }

  /// Upload a user profile photo.
  ///
  /// [userId] is used as the public ID so repeated uploads overwrite the
  /// previous image instead of creating orphaned files.
  Future<String> uploadProfileImage(File imageFile, String userId) {
    return _uploadImageBytes(
      bytes: imageFile.readAsBytesSync(),
      filename: 'profile_$userId.jpg',
      folder: '$_baseFolder/profiles',
      publicId: 'profiles/profile_$userId',
    );
  }

  Future<String> uploadImageFile(
    File imageFile, {
    String? folder,
    String? fileName,
  }) async {
    return _uploadImageBytes(
      bytes: await imageFile.readAsBytes(),
      filename: fileName ?? imageFile.path.split(Platform.pathSeparator).last,
      folder: folder ?? _baseFolder,
    );
  }

  /// Upload a class's curriculum PDF.
  ///
  /// Uses Cloudinary's `raw/upload` endpoint (not `image/upload`) since a
  /// PDF isn't an image resource, and a larger size limit than product
  /// images since curriculum PDFs with many lessons can be sizeable.
  ///
  /// [className] is used as a stable public ID so re-uploading a new PDF for
  /// the same class overwrites the previous file instead of orphaning it.
  Future<String> uploadCurriculumPdf(File pdfFile, String className) =>
      uploadCurriculumPdfBytes(pdfFile.readAsBytesSync(), className);

  /// Byte-based variant (works on web, where picked files have no path).
  Future<String> uploadCurriculumPdfBytes(List<int> bytes, String className) {
    final safeClassName = className
        .trim()
        .replaceAll(RegExp(r'[^\w؀-ۿ]+'), '_');
    return _uploadRawBytes(
      bytes: bytes,
      filename: 'curriculum_$safeClassName.pdf',
      folder: '$_baseFolder/curriculum',
      publicId: 'curriculum/curriculum_$safeClassName',
    );
  }

  // ── Core upload ───────────────────────────────────────────────────────────

  Future<String> _uploadImageBytes({
    required List<int> bytes,
    required String filename,
    required String folder,
    String? publicId,
  }) async {
    if (!isConfigured) {
      throw Exception(
        'Cloudinary is not configured. '
        'Pass CLOUDINARY_CLOUD_NAME and CLOUDINARY_UPLOAD_PRESET via --dart-define.',
      );
    }

    if (bytes.length > _maxFileSizeInBytes) {
      throw Exception('Image must be 5 MB or smaller.');
    }

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$_cloudName/image/upload',
    );

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = _uploadPreset
      ..fields['folder'] = folder
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename.isEmpty ? 'image.jpg' : filename,
        ),
      );

    // Setting public_id lets Cloudinary overwrite the previous file on
    // re-upload (e.g. when a user updates their profile photo).
    if (publicId != null && publicId.isNotEmpty) {
      request.fields['public_id'] = publicId;
    }

    final response = await _httpClient.send(request).timeout(_uploadTimeout);
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errorMessage = _extractErrorMessage(responseBody);
      throw Exception('Cloudinary upload failed: $errorMessage');
    }

    final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
    final secureUrl = decoded['secure_url'] as String?;
    if (secureUrl == null || secureUrl.isEmpty) {
      throw Exception('Cloudinary did not return a secure_url.');
    }

    return secureUrl;
  }

  /// Uploads a non-image file (e.g. a PDF) via Cloudinary's `raw/upload`
  /// endpoint. Kept separate from `_uploadImageBytes` since raw files have a
  /// different size limit, timeout, and endpoint than product images.
  Future<String> _uploadRawBytes({
    required List<int> bytes,
    required String filename,
    required String folder,
    String? publicId,
  }) async {
    if (!isConfigured) {
      throw Exception(
        'Cloudinary is not configured. '
        'Pass CLOUDINARY_CLOUD_NAME and CLOUDINARY_UPLOAD_PRESET via --dart-define.',
      );
    }

    if (bytes.length > _maxPdfSizeInBytes) {
      throw Exception('File must be 20 MB or smaller.');
    }

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$_cloudName/raw/upload',
    );

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = _uploadPreset
      ..fields['folder'] = folder
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename.isEmpty ? 'file.pdf' : filename,
        ),
      );

    if (publicId != null && publicId.isNotEmpty) {
      request.fields['public_id'] = publicId;
    }

    final response = await _httpClient
        .send(request)
        .timeout(_pdfUploadTimeout);
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errorMessage = _extractErrorMessage(responseBody);
      throw Exception('Cloudinary upload failed: $errorMessage');
    }

    final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
    final secureUrl = decoded['secure_url'] as String?;
    if (secureUrl == null || secureUrl.isEmpty) {
      throw Exception('Cloudinary did not return a secure_url.');
    }

    return secureUrl;
  }

  /// Upload a hymn's audio or video file.
  ///
  /// Cloudinary serves both audio and video from the `video/upload` endpoint
  /// (audio is a video resource with no visual track), so a single method
  /// covers both. Returns the secure URL to store on the hymn.
  Future<String> uploadHymnMedia(File file) async {
    final name = file.path.split(Platform.pathSeparator).last;
    return _uploadVideoBytes(
      bytes: await file.readAsBytes(),
      filename: name.isEmpty ? 'hymn_media' : name,
      folder: '$_baseFolder/hymns',
    );
  }

  /// Pick a video from the gallery (lesson videos).
  Future<XFile?> pickVideoFromGallery() =>
      _picker.pickVideo(source: ImageSource.gallery);

  /// Upload a weekly lesson's video (`video/upload`).
  Future<String> uploadLessonVideo(XFile video, String className) async =>
      _uploadVideoBytes(
        bytes: await video.readAsBytes(),
        filename: video.name.isEmpty ? 'lesson_video.mp4' : video.name,
        folder: '$_baseFolder/curriculum_videos',
      );

  /// Upload a recitation recorded in the browser (webm/opus bytes).
  Future<String> uploadHymnRecitationBytes(
    List<int> bytes,
    String childId, {
    String ext = 'webm',
  }) => _uploadVideoBytes(
    bytes: bytes,
    filename: recitationFileName(childId, DateTime.now(), ext: ext),
    folder: '$_baseFolder/hymn_recitations',
  );

  /// Upload a child's recorded hymn recitation (audio, `video/upload`).
  Future<String> uploadHymnRecitation(File file, String childId) async =>
      _uploadVideoBytes(
        bytes: await file.readAsBytes(),
        filename: recitationFileName(childId, DateTime.now()),
        folder: '$_baseFolder/hymn_recitations',
      );

  /// Uploads an audio/video file via Cloudinary's `video/upload` endpoint,
  /// with a larger size limit and longer timeout than images or PDFs.
  Future<String> _uploadVideoBytes({
    required List<int> bytes,
    required String filename,
    required String folder,
    String? publicId,
  }) async {
    if (!isConfigured) {
      throw Exception(
        'Cloudinary is not configured. '
        'Pass CLOUDINARY_CLOUD_NAME and CLOUDINARY_UPLOAD_PRESET via --dart-define.',
      );
    }

    if (bytes.length > _maxMediaSizeInBytes) {
      throw Exception('Media file must be 100 MB or smaller.');
    }

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$_cloudName/video/upload',
    );

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = _uploadPreset
      ..fields['folder'] = folder
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename.isEmpty ? 'hymn_media' : filename,
        ),
      );

    if (publicId != null && publicId.isNotEmpty) {
      request.fields['public_id'] = publicId;
    }

    final response =
        await _httpClient.send(request).timeout(_mediaUploadTimeout);
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errorMessage = _extractErrorMessage(responseBody);
      throw Exception('Cloudinary upload failed: $errorMessage');
    }

    final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
    final secureUrl = decoded['secure_url'] as String?;
    if (secureUrl == null || secureUrl.isEmpty) {
      throw Exception('Cloudinary did not return a secure_url.');
    }

    return secureUrl;
  }

  String _extractErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final error = decoded['error'];
      if (error is Map<String, dynamic>) {
        final message = error['message'] as String?;
        if (message != null && message.isNotEmpty) {
          return message;
        }
      }
    } catch (_) {
      // Keep a generic fallback for non-JSON responses.
    }

    return 'unexpected response from Cloudinary';
  }
}

/// A unique file name per recitation upload. A fixed name made a re-send
/// fail when the upload preset derives the public id from the filename
/// (unsigned uploads may not overwrite an existing asset).
String recitationFileName(String childId, DateTime now, {String ext = 'm4a'}) =>
    'recitation_${childId}_${now.millisecondsSinceEpoch}.$ext';
