// lib/core/services/notification_service.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import '../models/notification_model.dart';

/// Result from Edge Function notification creation
class NotificationResult {
  final bool success;
  final String? notificationId;
  final int? pushSent;        // Number of pushes successfully sent
  final String? pushError;    // Optional: comma-separated error messages
  final String? error;        // Optional: error message if success=false

  NotificationResult({
    required this.success,
    this.notificationId,
    this.pushSent,
    this.pushError,
    this.error,
  });

  factory NotificationResult.fromJson(Map<String, dynamic> json) => NotificationResult(
    success: json['success'] ?? false,
    notificationId: json['notificationId'] as String?,
    pushSent: json['pushSent'] as int?,
    pushError: json['pushError'] as String?,
    error: json['error'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'success': success,
    if (notificationId != null) 'notificationId': notificationId,
    if (pushSent != null) 'pushSent': pushSent,
    if (pushError != null) 'pushError': pushError,
    if (error != null) 'error': error,
  };

  @override
  String toString() => 'NotificationResult(success: $success, notificationId: $notificationId, pushSent: $pushSent, error: $error)';
}

/// Input for creating a notification via Edge Function
class NotificationInput {
  final String title;
  final String body;
  final String? imageUrl;
  final Map<String, dynamic>? data;
  final String? userId;       // null = global notification
  final String? type;
  final String? actionUrl;
  final bool sendPush;        // Whether to send FCM push (default: true)
  final List<String>? fcmTokens; // Optional: target specific tokens

  NotificationInput({
    required this.title,
    required this.body,
    this.imageUrl,
    this.data,
    this.userId,
    this.type,
    this.actionUrl,
    this.sendPush = true,
    this.fcmTokens,
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'body': body,
    if (imageUrl != null) 'imageUrl': imageUrl,
    if (data != null) 'data': data,
    if (userId != null) 'userId': userId,
    if (type != null) 'type': type,
    if (actionUrl != null) 'actionUrl': actionUrl,
    'sendPush': sendPush,
    if (fcmTokens != null) 'fcmTokens': fcmTokens,
  };
}

/// Service for managing notifications via Firestore + Supabase Edge Functions
class NotificationService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  // Edge Function configuration (loaded from --dart-define or secure storage)
  final String _edgeFunctionUrl;
  final String _adminApiKey;

  // Audio player for notification SFX
  final AudioPlayer _audioPlayer = AudioPlayer();
  static const String _sfxPath = 'sfx/on_message.mp3';

  NotificationService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    String? edgeFunctionUrl,
    String? adminApiKey,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
  // Load from compile-time defines (production) or fallback
        _edgeFunctionUrl = edgeFunctionUrl ??
            const String.fromEnvironment(
              'SUPABASE_NOTIFICATION_URL',
              defaultValue: 'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/send-notification',
            ),
        _adminApiKey = adminApiKey ??
            const String.fromEnvironment('ADMIN_API_KEY', defaultValue: '');

  // ============ Firestore Collection Reference ============
  CollectionReference<Map<String, dynamic>> get _notificationsCollection =>
      _firestore.collection('notifications').withConverter<Map<String, dynamic>>(
        fromFirestore: (snapshot, _) => snapshot.data()!,
        toFirestore: (data, _) => data,
      );

  // ============ Helper: Current User ID ============
  String? get _currentUserId => _auth.currentUser?.uid;

  // ============ 🔊 SFX: Play notification sound ============

  /// Plays the notification SFX from assets.
  /// Safe to call from foreground and background (when isolate has Flutter engine).
  Future<void> _playSfx() async {
    try {
      await _audioPlayer.play(AssetSource(_sfxPath));
      debugPrint('🔊 Notification SFX played');
    } catch (e) {
      // Never let audio errors break notification flow
      debugPrint('⚠️ Failed to play notification SFX: $e');
    }
  }

  /// Call this from your FCM foreground listener in main.dart:
  ///
  /// ```dart
  /// FirebaseMessaging.onMessage.listen((message) {
  ///   notificationService.handleForegroundMessage(message);
  /// });
  /// ```
  Future<void> handleForegroundMessage(RemoteMessage message) async {
    debugPrint('📬 Foreground FCM message received: ${message.messageId}');
    await _playSfx();
    await saveNotificationFromRemoteMessage(message);
  }

  // ============ 🔔 READ: Existing Firestore Methods (Preserved) ============

  /// Stream of notifications for current user (user-specific + global).
  ///
  /// Uses two queries the security rules can verify (own + global) instead
  /// of reading the whole collection and filtering on the client.
  Stream<List<NotificationModel>> getUserNotifications() {
    final uid = _currentUserId;
    if (uid == null) {
      return Stream.value([]);
    }

    final own = _orderedOrFallback(
      _notificationsCollection.where('userId', isEqualTo: uid),
      limit: 100,
    );
    final global = _orderedOrFallback(
      _notificationsCollection.where('userId', isNull: true),
      limit: 50,
    );

    return _combineLatest2<List<NotificationModel>, List<NotificationModel>>(own, global, (a, b) {
      final seen = <String>{};
      final merged = <NotificationModel>[
        for (final n in [...a, ...b])
          if (seen.add(n.id)) n,
      ]..sort((x, y) => _millis(y.timestamp).compareTo(_millis(x.timestamp)));
      return merged;
    });
  }

  /// Runs [query] ordered by timestamp (needs the userId+timestamp index).
  /// If the index is not deployed yet, falls back to an unordered query and
  /// sorts on the client so the inbox still works. Errors become an empty list
  /// so one failing half never blanks the whole inbox.
  Stream<List<NotificationModel>> _orderedOrFallback(
    Query<Map<String, dynamic>> query, {
    required int limit,
  }) {
    List<NotificationModel> toModels(QuerySnapshot<Map<String, dynamic>> s) =>
        s.docs.map((doc) => NotificationModel.fromFirestore(doc)).toList()
          ..sort((x, y) =>
              _millis(y.timestamp).compareTo(_millis(x.timestamp)));

    late StreamController<List<NotificationModel>> controller;
    StreamSubscription? sub;

    void listenFallback() {
      sub = query.limit(limit).snapshots().map(toModels).listen(
        controller.add,
        onError: (Object e) {
          debugPrint('❌ Notifications query failed: $e');
          controller.add(const []);
        },
      );
    }

    controller = StreamController<List<NotificationModel>>(
      onListen: () {
        sub = query
            .orderBy('timestamp', descending: true)
            .limit(limit)
            .snapshots()
            .map(toModels)
            .listen(
          controller.add,
          onError: (Object e) {
            if (e is FirebaseException && e.code == 'failed-precondition') {
              debugPrint(
                  '⚠️ notifications index missing — using unordered query. '
                  'Run: firebase deploy --only firestore:indexes');
              sub?.cancel();
              listenFallback();
            } else {
              debugPrint('❌ Notifications query failed: $e');
              controller.add(const []);
            }
          },
        );
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  static int _millis(dynamic ts) {
    if (ts is Timestamp) return ts.millisecondsSinceEpoch;
    if (ts is DateTime) return ts.millisecondsSinceEpoch;
    return 0;
  }

  /// Emits [combine] of the latest values of [a] and [b] once both emitted.
  static Stream<R> _combineLatest2<T, R>(
    Stream<T> a,
    Stream<T> b,
    R Function(T, T) combine,
  ) {
    late StreamController<R> controller;
    StreamSubscription<T>? subA;
    StreamSubscription<T>? subB;
    T? lastA;
    T? lastB;
    var hasA = false;
    var hasB = false;

    void emit() {
      if (hasA && hasB) controller.add(combine(lastA as T, lastB as T));
    }

    controller = StreamController<R>(
      onListen: () {
        subA = a.listen((v) {
          lastA = v;
          hasA = true;
          emit();
        }, onError: controller.addError);
        subB = b.listen((v) {
          lastB = v;
          hasB = true;
          emit();
        }, onError: controller.addError);
      },
      onCancel: () async {
        await subA?.cancel();
        await subB?.cancel();
      },
    );
    return controller.stream;
  }

  /// Stream of all notifications (for admin view)
  Stream<List<NotificationModel>> getAllNotifications() {
    return _notificationsCollection
        .orderBy('timestamp', descending: true)
        .limit(100)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => NotificationModel.fromFirestore(doc))
          .toList();
    });
  }

  /// Mark a single notification as read
  Future<void> markAsRead(String notificationId) async {
    try {
      await _notificationsCollection.doc(notificationId).update({
        'isRead': true,
      });
    } catch (e) {
      debugPrint('❌ Error marking notification as read: $e');
      rethrow;
    }
  }

  /// Mark all notifications as read for current user
  Future<void> markAllAsRead() async {
    final uid = _currentUserId;
    if (uid == null) return;

    try {
      final results = await Future.wait([
        _notificationsCollection
            .where('userId', isEqualTo: uid)
            .where('isRead', isEqualTo: false)
            .get(),
        _notificationsCollection
            .where('userId', isNull: true)
            .where('isRead', isEqualTo: false)
            .get(),
      ]);

      final docs = [for (final r in results) ...r.docs];
      // Firestore batches are capped at 500 writes.
      for (var i = 0; i < docs.length; i += 450) {
        final batch = _firestore.batch();
        for (final doc in docs.skip(i).take(450)) {
          batch.update(doc.reference, {'isRead': true});
        }
        await batch.commit();
      }
    } catch (e) {
      debugPrint('❌ Error marking all notifications as read: $e');
      rethrow;
    }
  }

  /// Delete a notification
  Future<void> deleteNotification(String notificationId) async {
    try {
      await _notificationsCollection.doc(notificationId).delete();
    } catch (e) {
      debugPrint('❌ Error deleting notification: $e');
      rethrow;
    }
  }

  /// Get unread count for current user (own + global)
  Stream<int> getUnreadCount() {
    final uid = _currentUserId;
    if (uid == null) {
      return Stream.value(0);
    }

    Stream<int> count(Query<Map<String, dynamic>> q) => q
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((s) => s.size)
        .transform(StreamTransformer<int, int>.fromHandlers(
          handleError: (e, st, sink) {
            debugPrint('❌ Unread count failed: $e');
            sink.add(0);
          },
        ));

    return _combineLatest2<int, int>(
      count(_notificationsCollection.where('userId', isEqualTo: uid)),
      count(_notificationsCollection.where('userId', isNull: true)),
      (a, b) => a + b,
    );
  }

  /// Clear all notifications for current user
  Future<void> clearAllNotifications() async {
    if (_currentUserId == null) return;

    try {
      final snapshot = await _notificationsCollection
          .where('userId', isEqualTo: _currentUserId)
          .get();

      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (e) {
      debugPrint('❌ Error clearing notifications: $e');
      rethrow;
    }
  }

  /// Save a Firebase RemoteMessage to Firestore notifications collection.
  /// Also plays SFX when called directly (e.g. from background handler).
  /// Used by background FCM handler in main.dart.
  Future<void> saveNotificationFromRemoteMessage(RemoteMessage message) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    // Pushes sent by the app's own senders already have an inbox document;
    // saving them again would show every message twice.
    if (message.data['inboxSaved'] == 'true' ||
        (message.data['notificationId']?.toString().isNotEmpty ?? false)) {
      return;
    }

    // Play SFX — called here for background/terminated app scenarios.
    // For foreground, prefer handleForegroundMessage() to avoid double-play.
    await _playSfx();

    try {
      await _notificationsCollection.add({
        'title': message.notification?.title ?? message.data['title'] ?? 'إشعار جديد',
        'body': message.notification?.body ?? message.data['body'] ?? '',
        'imageUrl': message.notification?.android?.imageUrl ?? message.data['imageUrl'],
        'data': message.data,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
        'userId': message.data['userId'] ?? userId, // Use provided userId or current user
        'type': message.data['type'] ?? 'message',
        'actionUrl': message.data['actionUrl'],
        'source': 'fcm', // Mark as received via FCM
      });
    } catch (e) {
      debugPrint('❌ Error saving FCM notification to Firestore: $e');
      rethrow;
    }
  }


  // ============ ✨ WRITE: Edge Function Integration (New) ============

  /// Create notification via Supabase Edge Function
  ///
  /// Saves to Firestore AND optionally sends FCM push notification.
  ///
  /// Usage:
  /// ```dart
  /// final result = await notificationService.createNotificationViaEdge(
  ///   title: 'Church Update',
  ///   body: 'New service schedule posted!',
  ///   userId: 'firebase-user-uid', // null for global
  ///   type: 'announcement',
  ///   actionUrl: '/screens/announcements',
  ///   sendPush: true,
  ///   data: {'screen': 'announcements', 'id': '123'},
  /// );
  ///
  /// if (result.success) {
  ///   debugPrint('✅ Notification created: ${result.notificationId}');
  ///   debugPrint('📱 Push sent to ${result.pushSent} devices');
  /// }
  /// ```
  Future<NotificationResult> createNotificationViaEdge({
    required String title,
    required String body,
    String? imageUrl,
    Map<String, dynamic>? data,
    String? userId, // null = global notification
    String? type,
    String? actionUrl,
    bool sendPush = true,
    List<String>? fcmTokens, // Optional: target specific tokens directly
  }) async {
    // Validate required fields
    if (title.trim().isEmpty || body.trim().isEmpty) {
      throw ArgumentError('Title and body are required');
    }

    // Validate admin API key is configured
    if (_adminApiKey.isEmpty) {
      throw Exception(
        'ADMIN_API_KEY not configured. '
            'Set via --dart-define=ADMIN_API_KEY=your-key',
      );
    }

    try {
      debugPrint('🔔 Sending notification via Edge Function: "$title"');

      final input = NotificationInput(
        title: title,
        body: body,
        imageUrl: imageUrl,
        data: data,
        userId: userId,
        type: type,
        actionUrl: actionUrl,
        sendPush: sendPush,
        fcmTokens: fcmTokens,
      );

      final response = await http.post(
        Uri.parse(_edgeFunctionUrl),
        headers: {
          'Content-Type': 'application/json',
          'apikey': _adminApiKey, // 🔐 Admin authentication
          'User-Agent': 'ChurchApp/1.0',
        },
        body: jsonEncode(input.toJson()),
      ).timeout(const Duration(seconds: 30));

      debugPrint('📡 Edge Function response: ${response.statusCode}');

      // Handle HTTP errors
      if (response.statusCode == 401) {
        throw Exception('Unauthorized: Invalid ADMIN_API_KEY');
      } else if (response.statusCode == 400) {
        final error = jsonDecode(response.body)['error'] ?? 'Bad request';
        throw Exception('Invalid request: $error');
      } else if (response.statusCode >= 500) {
        throw Exception('Edge Function server error: ${response.statusCode}');
      } else if (response.statusCode != 200) {
        // Check if response is HTML error page (common with misconfigured APIs)
        if (response.body.trim().startsWith('<')) {
          throw Exception('Edge Function returned HTML error (check URL/credentials)');
        }
        throw Exception('Unexpected response: ${response.statusCode}');
      }

      // Parse JSON response
      final Map<String, dynamic> responseData;
      try {
        responseData = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (e) {
        throw Exception('Failed to parse Edge Function response: ${response.body}');
      }

      // Check for success flag
      if (responseData['success'] != true) {
        final errorMsg = responseData['error'] ?? 'Notification creation failed';
        throw Exception('Edge Function error: $errorMsg');
      }

      final result = NotificationResult.fromJson(responseData);
      debugPrint('✅ Notification created: ${result.notificationId}, push sent: ${result.pushSent}');

      return result;

    } on http.ClientException catch (e) {
      debugPrint('❌ Network error: $e');
      throw Exception('Network error: Check connection and function URL');
    } on TimeoutException catch (e) {
      debugPrint('❌ Timeout: $e');
      throw Exception('Request timed out after 30 seconds');
    } catch (e) {
      debugPrint('❌ Unexpected error in createNotificationViaEdge: $e');
      rethrow;
    }
  }

  /// Convenience: Create global notification (all users)
  Future<NotificationResult> createGlobalNotification({
    required String title,
    required String body,
    String? imageUrl,
    Map<String, dynamic>? data,
    String? type,
    String? actionUrl,
    bool sendPush = true,
  }) {
    return createNotificationViaEdge(
      title: title,
      body: body,
      imageUrl: imageUrl,
      data: data,
      userId: null, // Global
      type: type,
      actionUrl: actionUrl,
      sendPush: sendPush,
    );
  }

  /// Convenience: Create user-specific notification
  Future<NotificationResult> createUserNotification({
    required String userId,
    required String title,
    required String body,
    String? imageUrl,
    Map<String, dynamic>? data,
    String? type,
    String? actionUrl,
    bool sendPush = true,
    List<String>? fcmTokens,
  }) {
    return createNotificationViaEdge(
      title: title,
      body: body,
      imageUrl: imageUrl,
      data: data,
      userId: userId,
      type: type,
      actionUrl: actionUrl,
      sendPush: sendPush,
      fcmTokens: fcmTokens,
    );
  }

  // ============ 🔍 Debug Helpers ============

  /// Check if Edge Function is reachable (for admin diagnostics)
  Future<bool> isEdgeFunctionAvailable() async {
    try {
      // 🔧 Use POST ping for reliable health check (OPTIONS not always supported)
      final response = await http.post(
        Uri.parse(_edgeFunctionUrl),
        headers: {
          'Content-Type': 'application/json',
          'apikey': _adminApiKey,
        },
        body: jsonEncode({'_healthCheck': true}),
      ).timeout(const Duration(seconds: 10));

      // Reachable if: success (200), valid request missing fields (400), or auth working (401)
      // Unreachable if: not found (404), server error (500+), or network failure
      final reachableCodes = [200, 400, 401];
      return reachableCodes.contains(response.statusCode);

    } on TimeoutException {
      debugPrint('⏱️ Edge Function health check timed out');
      return false;
    } on http.ClientException catch (e) {
      debugPrint('🌐 Network error checking Edge Function: $e');
      return false;
    } catch (e) {
      debugPrint('❓ Unexpected error in health check: $e');
      return false;
    }
  }

  /// Log configuration status (debug only)
  void logConfig({bool verbose = false}) {
    if (verbose) {
      debugPrint('🔔 NotificationService Config:');
      debugPrint('   Edge Function URL: $_edgeFunctionUrl');
      debugPrint('   ADMIN_API_KEY set: ${_adminApiKey.isNotEmpty}');
      debugPrint('   Current user: ${_currentUserId ?? "none"}');
    }
  }

  /// Dispose audio resources when service is no longer needed
  Future<void> dispose() async {
    await _audioPlayer.dispose();
  }
}