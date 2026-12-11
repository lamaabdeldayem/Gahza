// lib/services/push_service.dart
//
// FCM (requirement H). Cloud Functions send the pushes; this class stores
// the device token, shows notifications while the app is open, and opens
// the right booking when a notification is tapped.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';

import 'db.dart';

class PushService {
  PushService._();

  static final _local = FlutterLocalNotificationsPlugin();
  static GoRouter? _router;
  static String? _token;
  static StreamSubscription<String>? _refreshSub;

  static const _channel = AndroidNotificationChannel(
    'zaffa_bookings',
    'Bookings',
    description: 'Requests, offers, confirmations and reminders',
    importance: Importance.high,
  );

  /// Call once after the router exists.
  static Future<void> init(GoRouter router) async {
    _router = router;
    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (r) => _open(r.payload),
      );
      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);

      // App open: FCM does not show a banner itself, so we do.
      FirebaseMessaging.onMessage.listen(_showForeground);
      // App in background, user taps the notification.
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data['route']));
      // App was terminated and opened from a notification.
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        Future<void>.delayed(const Duration(milliseconds: 600),
            () => _open(initial.data['route']));
      }
    } catch (e) {
      debugPrint('Push init failed: $e');
    }
  }

  static void _open(String? route) {
    if (route == null || route.isEmpty || _router == null) return;
    _router!.push(route);
  }

  /// Booking id of the chat on screen right now (set by ChatScreen), so a
  /// new message there doesn't also pop a notification banner.
  static String? openChatId;

  static Future<void> _showForeground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null) return;
    if (m.data['type'] == 'chat' && m.data['bookingId'] == openChatId) return;
    await _local.show(
      id: m.hashCode,
      title: n.title,
      body: n.body,
      payload: m.data['route'] as String?,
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
  }

  /// Asks for permission and saves this device's token on users/{uid}.
  static Future<void> registerUser(String uid) async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      // Registration tokens are what the Admin SDK's sendEachForMulticast
      // expects, so we keep using getToken() (the new FID API targets a
      // different send path).
      // ignore: deprecated_member_use
      _token = await messaging.getToken();
      if (_token != null) {
        await Db.users.doc(uid).update({
          'fcmTokens': FieldValue.arrayUnion([_token]),
        });
      }
      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = messaging.onTokenRefresh.listen((t) async {
        _token = t;
        await Db.users.doc(uid).update({
          'fcmTokens': FieldValue.arrayUnion([t]),
        });
      });
    } catch (e) {
      debugPrint('FCM registration failed: $e');
    }
  }

  /// Stop sending this account's pushes to this phone (on sign-out).
  static Future<void> unregisterUser(String uid) async {
    await _refreshSub?.cancel();
    _refreshSub = null;
    final t = _token;
    if (t == null) return;
    try {
      await Db.users.doc(uid).update({
        'fcmTokens': FieldValue.arrayRemove([t]),
      });
    } catch (_) {}
  }
}
