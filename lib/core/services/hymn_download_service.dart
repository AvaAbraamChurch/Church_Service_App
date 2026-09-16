import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Downloads hymn audio to local storage so it can be played offline.
///
/// Files are stored in the app documents directory under `hymns/`, keyed by
/// the hymn id, so a downloaded hymn survives app restarts and is available
/// with no network. The player ([AudioPlayerService.play]) prefers the local
/// file when one exists (see `localPathIfDownloaded`).
class HymnDownloadService {
  static final HymnDownloadService _instance = HymnDownloadService._internal();
  factory HymnDownloadService() => _instance;
  HymnDownloadService._internal();

  Future<Directory> _hymnsDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/hymns');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _extFromUrl(String audioUrl) {
    final uri = Uri.tryParse(audioUrl);
    final path = uri?.path ?? audioUrl;
    final dot = path.lastIndexOf('.');
    if (dot != -1 && path.length - dot <= 5) {
      return path.substring(dot).split('?').first;
    }
    return '.mp3';
  }

  String _fileName(String hymnId, String audioUrl) {
    final safeId = hymnId.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return 'hymn_$safeId${_extFromUrl(audioUrl)}';
  }

  Future<File> _fileFor(String hymnId, String audioUrl) async {
    final dir = await _hymnsDir();
    return File('${dir.path}/${_fileName(hymnId, audioUrl)}');
  }

  /// Local file path if the hymn is downloaded, otherwise null.
  Future<String?> localPathIfDownloaded(String hymnId, String audioUrl) async {
    try {
      final f = await _fileFor(hymnId, audioUrl);
      return await f.exists() ? f.path : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> isDownloaded(String hymnId, String audioUrl) async {
    return (await localPathIfDownloaded(hymnId, audioUrl)) != null;
  }

  /// Downloads [audioUrl] to local storage for [hymnId], reporting progress
  /// (0.0–1.0) when the server provides a content length. Writes to a `.part`
  /// file first and renames on success so a failed/partial download never
  /// looks like a complete one.
  Future<File> download(
    String hymnId,
    String audioUrl, {
    void Function(double progress)? onProgress,
  }) async {
    final file = await _fileFor(hymnId, audioUrl);
    final tmp = File('${file.path}.part');
    final client = http.Client();
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(audioUrl));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw Exception('فشل التحميل (${response.statusCode})');
      }

      final total = response.contentLength ?? 0;
      var received = 0;
      sink = tmp.openWrite();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && onProgress != null) {
          onProgress(received / total);
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (await file.exists()) {
        await file.delete();
      }
      await tmp.rename(file.path);
      return file;
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      rethrow;
    } finally {
      client.close();
    }
  }

  /// Removes the downloaded file for a hymn (frees storage).
  Future<void> delete(String hymnId, String audioUrl) async {
    try {
      final f = await _fileFor(hymnId, audioUrl);
      if (await f.exists()) await f.delete();
    } catch (_) {
      // best-effort
    }
  }
}
