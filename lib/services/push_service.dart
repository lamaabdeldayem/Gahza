// lib/services/push_service.dart

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';

import '../core/app_routes.dart';
import '../core/artist_onboarding_gate.dart';
import '../core/firebase_environment.dart';
import '../core/notification_queue.dart';
import '../core/notification_routes.dart';

import '../models/app_user.dart';
import '../providers/session_provider.dart';

import 'db.dart';
import 'local_store.dart';

class PushService {
  PushService._();

  static final _local = FlutterLocalNotificationsPlugin();

  static final _queue = NotificationQueue();

  static GoRouter? _router;
  static SessionProvider? _session;

  static String? _token;
  static String? _registeredUid;
  static String? _lastSessionUid;

  static bool _initialized = false;
  static bool _navigationScheduled = false;

  static int _registrationVersion = 0;
  static int _lifecycleVersion = 0;

  static StreamSubscription<String>? _refreshSub;

  static StreamSubscription<RemoteMessage>? _foregroundSub;

  static StreamSubscription<RemoteMessage>? _openedSub;

  static const _channel = AndroidNotificationChannel(
    'zaffa_bookings',
    'Bookings',
    description: 'Requests, offers, confirmations and reminders',
    importance: Importance.high,
  );

  // ==========================================
  // INITIALIZATION
  // ==========================================

  static Future<void> init(GoRouter router, SessionProvider session) async {
    // Firebase Messaging is not available
    // in our local emulator environment.
    if (FirebaseEnvironment.useEmulators) {
      return;
    }

    if (_initialized) return;

    _initialized = true;

    final version = ++_lifecycleVersion;

    _router = router;
    _session = session;
    _lastSessionUid = session.uid;

    session.addListener(_onSessionChanged);

    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            // Asked later on the permissions screen, not at launch.
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),

        onDidReceiveNotificationResponse: (response) {
          _openLocalPayload(response.payload);
        },
      );

      if (version != _lifecycleVersion) return;

      await _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);

      if (version != _lifecycleVersion) return;

      // Foreground notifications.
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        unawaited(_showForeground(message));
      });

      // Background notification taps.
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _openRemoteMessage,
      );

      // Cold start from a local notification.
      final localLaunch = await _local.getNotificationAppLaunchDetails();

      if (version != _lifecycleVersion) return;

      if (localLaunch?.didNotificationLaunchApp == true) {
        _openLocalPayload(localLaunch?.notificationResponse?.payload);
      }

      // Cold start from Firebase Cloud Messaging.
      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();

      if (version != _lifecycleVersion) return;

      if (initialMessage != null) {
        _openRemoteMessage(initialMessage);
      }

      _scheduleNavigation();
    } catch (error) {
      debugPrint('Push initialization failed: $error');
    }
  }

  // ==========================================
  // OPEN FROM NOTIFICATION
  // ==========================================

  static void openFromNotification(
    Object? payload, {
    String? messageId,
    String? recipientUid,
  }) {
    if (FirebaseEnvironment.useEmulators) return;

    final accepted = _queue.enqueue(
      payload,
      messageId: messageId,
      recipientUid: recipientUid ?? _session?.uid,
    );

    if (!accepted) {
      debugPrint('Notification ignored: invalid or duplicate payload.');

      return;
    }

    _scheduleNavigation();
  }

  static void _openRemoteMessage(RemoteMessage message) {
    final recipient = message.data['recipientUid'];

    openFromNotification(
      message.data,
      messageId: message.messageId,
      recipientUid: recipient is String ? recipient : null,
    );
  }

  static void _openLocalPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;

    // New local notifications contain JSON.
    try {
      final decoded = jsonDecode(payload);

      if (decoded is Map) {
        final id = decoded['messageId'];
        final recipient = decoded['recipientUid'];

        openFromNotification(
          decoded,
          messageId: id is String ? id : null,
          recipientUid: recipient is String ? recipient : null,
        );

        return;
      }
    } catch (_) {
      // Older notifications contain a plain route.
    }

    openFromNotification(payload);
  }

  // ==========================================
  // SESSION-AWARE NAVIGATION
  // ==========================================

  static void _onSessionChanged() {
    final session = _session;

    if (session == null) return;

    final currentUid = session.uid;

    // Discard queued notifications when switching
    // from an existing account to another account.
    if (_lastSessionUid != null && currentUid != _lastSessionUid) {
      _queue.clear();
    }

    _lastSessionUid = currentUid;

    // Also clear notifications after signing out.
    if (session.status == SessionStatus.signedOut) {
      _queue.clear();
      return;
    }

    _scheduleNavigation();
  }

  static bool _sessionReady(SessionProvider session) {
    if (!session.isReady ||
        session.uid == null ||
        session.role == null ||
        session.isRegistering ||
        session.isCompletingProfile) {
      return false;
    }

    // Artists must complete mandatory onboarding.
    if (session.role == UserRole.artist &&
        session.artistOnboardingStatus != ArtistOnboardingStatus.completed) {
      return false;
    }

    return true;
  }

  static void _scheduleNavigation() {
    if (_navigationScheduled ||
        !_queue.hasPending ||
        _router == null ||
        _session == null) {
      return;
    }

    if (!_sessionReady(_session!)) {
      return;
    }

    _navigationScheduled = true;

    final version = _lifecycleVersion;

    // Wait until Flutter has finished building
    // the current frame before navigating.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (version != _lifecycleVersion) return;

      _navigationScheduled = false;

      _flushPendingNotification();
    });

    WidgetsBinding.instance.ensureVisualUpdate();
  }

  static void _flushPendingNotification() {
    final router = _router;
    final session = _session;

    if (router == null || session == null || !_sessionReady(session)) {
      return;
    }

    final route = _queue.take(sessionReady: true, currentUid: session.uid);

    if (route == null) return;

    final role = session.role!;

    if (!AppRoutes.canAccess(role, route)) {
      debugPrint('Notification destination is not permitted.');

      return;
    }

    final currentLocation = router.routeInformationProvider.value.uri.path;

    // Avoid adding the same screen twice.
    if (currentLocation == route) return;

    try {
      unawaited(router.push<void>(route).then<void>((_) {}));
    } catch (error) {
      debugPrint('Notification navigation failed: $error');
    }
  }

  // ==========================================
  // FOREGROUND NOTIFICATIONS
  // ==========================================

  /// Booking id of the chat on screen right now (set by ChatScreen), so a
  /// new message there doesn't also pop a notification banner.
  static String? openChatId;

  static Future<void> _showForeground(RemoteMessage message) async {
    final notification = message.notification;

    if (notification == null) return;

    if (message.data['type'] == 'chat' && message.data['bookingId'] == openChatId) {
      return;
    }

    final route = NotificationRoutes.resolve(message.data);

    final recipient = message.data['recipientUid'];
    final currentUid = _session?.uid;

    if (currentUid == null) return;

    if (recipient is String && recipient != currentUid) {
      return;
    }

    final payload = route == null
        ? null
        : jsonEncode({
            'route': route,
            'messageId': message.messageId ?? 'local-${message.hashCode}',
            'recipientUid': recipient is String ? recipient : currentUid,
          });

    try {
      await _local.show(
        id: message.hashCode,
        title: notification.title,
        body: notification.body,
        payload: payload,

        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),

          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (error) {
      debugPrint('Unable to show notification: $error');
    }
  }

  // ==========================================
  // REGISTER DEVICE TOKEN
  // ==========================================

  static Future<void> registerUser(String uid) async {
    if (FirebaseEnvironment.useEmulators) return;

    final version = ++_registrationVersion;

    _registeredUid = uid;

    await _refreshSub?.cancel();
    _refreshSub = null;

    bool isCurrent() {
      return version == _registrationVersion &&
          _registeredUid == uid &&
          FirebaseAuth.instance.currentUser?.uid == uid;
    }

    try {
      final messaging = FirebaseMessaging.instance;

      // Only show the system dialog after the permissions screen explained
      // why; before that, just use whatever the user already allowed.
      final permission = LocalStore.settings.get('permissionsPrimerSeen') == true
          ? await messaging.requestPermission()
          : await messaging.getNotificationSettings();

      if (!isCurrent()) return;

      if (permission.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      // ignore: deprecated_member_use
      final token = await messaging.getToken();

      if (!isCurrent()) return;

      _token = token;

      if (token != null) {
        // set+merge, not update: accounts made before private/meta existed
        // don't have the document yet, and update() would fail on them.
        await Db.privateMeta(uid).set({
          'fcmTokens': FieldValue.arrayUnion([token]),
        }, SetOptions(merge: true));
      }

      if (!isCurrent()) return;

      // ignore: deprecated_member_use
      _refreshSub = messaging.onTokenRefresh.listen((newToken) async {
        if (!isCurrent()) return;

        final previousToken = _token;

        try {
          final ref = Db.privateMeta(uid);

          if (previousToken != null && previousToken != newToken) {
            await ref.update({
              'fcmTokens': FieldValue.arrayRemove([previousToken]),
            });
          }

          if (!isCurrent()) return;

          await ref.set({
            'fcmTokens': FieldValue.arrayUnion([newToken]),
          }, SetOptions(merge: true));

          if (isCurrent()) {
            _token = newToken;
          }
        } catch (error) {
          debugPrint('FCM token refresh failed: $error');
        }
      });
    } catch (error) {
      debugPrint('FCM registration failed: $error');
    }
  }

  // ==========================================
  // UNREGISTER DEVICE TOKEN
  // ==========================================

  static Future<void> unregisterUser(String uid) async {
    if (FirebaseEnvironment.useEmulators) return;

    _registrationVersion++;

    _queue.clear();

    final subscription = _refreshSub;
    _refreshSub = null;

    final token = _token;

    _token = null;
    _registeredUid = null;

    await subscription?.cancel();

    if (token == null) return;

    try {
      await Db.privateMeta(uid).update({
        'fcmTokens': FieldValue.arrayRemove([token]),
      });
    } catch (error) {
      debugPrint('FCM token cleanup failed: $error');
    }
  }

  // ==========================================
  // CLEANUP
  // ==========================================

  static void dispose() {
    _lifecycleVersion++;
    _registrationVersion++;

    _session?.removeListener(_onSessionChanged);

    unawaited(_foregroundSub?.cancel());
    unawaited(_openedSub?.cancel());
    unawaited(_refreshSub?.cancel());

    _foregroundSub = null;
    _openedSub = null;
    _refreshSub = null;

    _router = null;
    _session = null;

    _lastSessionUid = null;
    _registeredUid = null;
    _token = null;

    _initialized = false;
    _navigationScheduled = false;

    _queue.reset();
  }
}
