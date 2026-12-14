// lib/features/common/permissions_screen.dart
//
// Shown once after the first sign-in on a device, before any system
// permission dialog: explains why Gahza wants each permission and only asks
// the OS when the user switches that row on.

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/layout.dart';
import '../../core/app_routes.dart';
import '../../core/gahza_ui.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/app_user.dart';
import '../../providers/session_provider.dart';
import '../../services/local_store.dart';
import '../../services/camera_permission.dart';
import '../../services/location_service.dart';
import '../../services/push_service.dart';

class PermissionsPrimer {
  PermissionsPrimer._();

  static const _key = 'permissionsPrimerSeen';

  /// True once the user has been through the permissions screen on this device.
  static bool get seen => LocalStore.settings.get(_key) == true;

  static Future<void> markSeen() => LocalStore.settings.put(_key, true);
}

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> with WidgetsBindingObserver {
  bool _notifications = false;
  bool _location = false;
  bool _camera = false;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCurrent();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from the phone's settings: show what is allowed now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadCurrent();
  }

  static bool _notifOk(NotificationSettings n) =>
      n.authorizationStatus == AuthorizationStatus.authorized ||
      n.authorizationStatus == AuthorizationStatus.provisional;

  static bool _locOk(LocationPermission l) =>
      l == LocationPermission.whileInUse || l == LocationPermission.always;

  Future<void> _loadCurrent() async {
    try {
      final n = await FirebaseMessaging.instance.getNotificationSettings();
      final l = await Geolocator.checkPermission();
      final c = await CameraPermission.status();
      if (!mounted) return;
      setState(() {
        _notifications = _notifOk(n);
        _location = _locOk(l);
        _camera = c == CameraAccess.granted;
      });
    } catch (e) {
      debugPrint('Permission check failed: $e');
    }
  }

  /// Phones only let the user take a permission back (or give one they
  /// refused before) in Settings, so those cases open Gahza's settings page.
  Future<void> _openSettings() async {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(context.tr(
        "Change this in your phone's settings for Gahza.",
        'غيّري ده من إعدادات الموبايل لجاهزة.',
      )),
    ));
    await Geolocator.openAppSettings();
  }

  Future<void> _toggleNotifications(bool on) async {
    if (!on) return _openSettings();
    setState(() => _asking = true);
    try {
      final before = await FirebaseMessaging.instance.getNotificationSettings();
      if (before.authorizationStatus == AuthorizationStatus.denied) {
        await _openSettings();
        return;
      }
      final result = await FirebaseMessaging.instance.requestPermission();
      final ok = _notifOk(result);
      if (!mounted) return;
      setState(() => _notifications = ok);
      final uid = context.read<SessionProvider>().uid;
      if (ok && uid != null) await PushService.registerUser(uid);
    } catch (e) {
      debugPrint('Notification permission failed: $e');
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _toggleLocation(bool on) async {
    if (!on) return _openSettings();
    setState(() => _asking = true);
    try {
      if (await Geolocator.checkPermission() == LocationPermission.deniedForever) {
        await _openSettings();
        return;
      }
      final pos = await LocationService.requestAndRefresh();
      final ok = pos != null || await LocationService.isAllowed();
      if (mounted) setState(() => _location = ok);
    } catch (e) {
      debugPrint('Location permission failed: $e');
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _toggleCamera(bool on) async {
    if (!on) return _openSettings();
    setState(() => _asking = true);
    try {
      if (await CameraPermission.status() == CameraAccess.blocked) {
        await _openSettings();
        return;
      }
      final result = await CameraPermission.request();
      if (mounted) setState(() => _camera = result == CameraAccess.granted);
    } catch (e) {
      debugPrint('Camera permission failed: $e');
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _finish() async {
    await PermissionsPrimer.markSeen();
    if (!mounted) return;
    // Opened from Profile → just go back there.
    if (context.canPop()) return context.pop();
    final role = context.read<SessionProvider>().role;
    context.go(role == null ? AppRoutes.splash : AppRoutes.homeFor(role));
  }

  @override
  Widget build(BuildContext context) {
    final isArtist = context.watch<SessionProvider>().role == UserRole.artist;

    return Scaffold(
      body: Column(
        children: [
          GahzaHeader(
            title: context.isAr ? const ['خلّي جاهزة ', 'جاهزة', ' ليكي.'] : const ['A couple of ', 'quick', ' things.'],
            subtitle: context.tr(
              'Gahza works best with these. You can change them any time in your phone settings.',
              'جاهزة بتشتغل أحسن بدول. تقدري تغيريهم في أي وقت من إعدادات الموبايل.',
            ),
          ),
          Expanded(
            child: ContentWidth(
              child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              children: [
                _PermissionCard(
                  icon: Icons.notifications_active_outlined,
                  title: context.tr('Notifications', 'الإشعارات'),
                  reason: isArtist
                      ? context.tr(
                          'Hear about new booking requests and client messages right away, so you never miss a bride.',
                          'اعرفي على طول لما يجيلك طلب حجز أو رسالة، عشان ماتفوتيش أي عروسة.')
                      : context.tr(
                          'Know the moment an artist replies, confirms your booking or sends you a message.',
                          'اعرفي أول ما الأرتست ترد أو تأكد الحجز أو تبعتلك رسالة.'),
                  value: _notifications,
                  onChanged: _asking ? null : _toggleNotifications,
                ),
                const SizedBox(height: 14),
                _PermissionCard(
                  icon: Icons.location_on_outlined,
                  title: context.tr('Location', 'الموقع'),
                  reason: isArtist
                      ? context.tr(
                          'Makes pinning your studio on the map quicker. Clients see the spot you pin, never your live location.',
                          'بيسهّل تحديد الاستوديو على الخريطة. العملاء بيشوفوا المكان اللي حددتيه، مش مكانك اللحظي.')
                      : context.tr(
                          'See which artists are near you and how far they are. Your location stays on your phone.',
                          'شوفي الأرتستات القريبة منك وبعدهم قد إيه. مكانك بيفضل على موبايلك.'),
                  value: _location,
                  onChanged: _asking ? null : _toggleLocation,
                ),
                const SizedBox(height: 14),
                _PermissionCard(
                  icon: Icons.photo_camera_outlined,
                  title: context.tr('Camera', 'الكاميرا'),
                  reason: isArtist
                      ? context.tr(
                          'Take a profile photo or send a picture in chat. Choosing from your gallery never needs this.',
                          'صوّري صورة لبروفايلك أو ابعتي صورة في الشات. اختيار صورة من المعرض مش محتاج ده.')
                      : context.tr(
                          'Take a photo of a look you love or for your profile. Choosing from your gallery never needs this.',
                          'صوّري لوك عاجبك أو صورة لبروفايلك. اختيار صورة من المعرض مش محتاج ده.'),
                  value: _camera,
                  onChanged: _asking ? null : _toggleCamera,
                ),
              ],
            ),
            ),
          ),
          GahzaBottomBar(
            child: GahzaPrimaryButton(
              label: context.canPop() ? context.tr('Done', 'تمام') : context.tr('Continue', 'كمّلي'),
              onPressed: _asking ? null : _finish,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.reason,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String reason;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GahzaCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: ZColors.blush, shape: BoxShape.circle),
            child: Icon(icon, size: 21, color: ZColors.rosewoodDark),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title,
                          style: ZType.ui(size: 15.5, weight: FontWeight.w700, color: scheme.onSurface)),
                    ),
                    Switch.adaptive(
                      value: value,
                      onChanged: onChanged,
                      activeTrackColor: ZColors.rosewood,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(reason,
                    style: ZType.ui(size: 13, color: scheme.onSurfaceVariant).copyWith(height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
