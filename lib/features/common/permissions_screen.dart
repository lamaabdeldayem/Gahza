// lib/features/common/permissions_screen.dart
//
// Shown once after the first sign-in on a device, before any system
// permission dialog: explains why Gahza wants each permission and only asks
// the OS when the user taps "Allow" on that row.

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/app_routes.dart';
import '../../core/gahza_ui.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/app_user.dart';
import '../../providers/session_provider.dart';
import '../../services/local_store.dart';
import '../../services/location_service.dart';
import '../../services/push_service.dart';

class PermissionsPrimer {
  PermissionsPrimer._();

  static const _key = 'permissionsPrimerSeen';

  /// True once the user has been through the permissions screen on this device.
  static bool get seen => LocalStore.settings.get(_key) == true;

  static Future<void> markSeen() => LocalStore.settings.put(_key, true);
}

enum _Status { unknown, allowed, denied }

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  _Status _notifications = _Status.unknown;
  _Status _location = _Status.unknown;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  /// Rows that are already allowed show as done instead of asking again.
  Future<void> _loadCurrent() async {
    try {
      final n = await FirebaseMessaging.instance.getNotificationSettings();
      final l = await Geolocator.checkPermission();
      if (!mounted) return;
      setState(() {
        if (n.authorizationStatus == AuthorizationStatus.authorized ||
            n.authorizationStatus == AuthorizationStatus.provisional) {
          _notifications = _Status.allowed;
        }
        if (l == LocationPermission.whileInUse || l == LocationPermission.always) {
          _location = _Status.allowed;
        }
      });
    } catch (e) {
      debugPrint('Permission check failed: $e');
    }
  }

  Future<void> _askNotifications() async {
    setState(() => _asking = true);
    try {
      final result = await FirebaseMessaging.instance.requestPermission();
      final ok = result.authorizationStatus == AuthorizationStatus.authorized ||
          result.authorizationStatus == AuthorizationStatus.provisional;
      if (!mounted) return;
      setState(() => _notifications = ok ? _Status.allowed : _Status.denied);
      final uid = context.read<SessionProvider>().uid;
      if (ok && uid != null) await PushService.registerUser(uid);
    } catch (e) {
      debugPrint('Notification permission failed: $e');
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _askLocation() async {
    setState(() => _asking = true);
    try {
      final pos = await LocationService.requestAndRefresh();
      final ok = pos != null || await LocationService.isAllowed();
      if (mounted) setState(() => _location = ok ? _Status.allowed : _Status.denied);
    } catch (e) {
      debugPrint('Location permission failed: $e');
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _finish() async {
    await PermissionsPrimer.markSeen();
    if (!mounted) return;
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
                  status: _notifications,
                  onAllow: _asking ? null : _askNotifications,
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
                  status: _location,
                  onAllow: _asking ? null : _askLocation,
                ),
                const SizedBox(height: 14),
                _PermissionCard(
                  icon: Icons.photo_camera_outlined,
                  title: context.tr('Camera & photos', 'الكاميرا والصور'),
                  reason: context.tr(
                    "Only when you add a photo (your profile picture or an inspiration look). We'll ask then.",
                    'بس لما تضيفي صورة (صورتك الشخصية أو لوك عاجبك). هنسألك ساعتها.',
                  ),
                  status: _Status.unknown,
                  onAllow: null,
                  infoOnly: true,
                ),
              ],
            ),
          ),
          GahzaBottomBar(
            child: GahzaPrimaryButton(
              label: context.tr('Continue', 'كمّلي'),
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
    required this.status,
    required this.onAllow,
    this.infoOnly = false,
  });

  final IconData icon;
  final String title;
  final String reason;
  final _Status status;
  final VoidCallback? onAllow;
  final bool infoOnly;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget trailing;
    if (infoOnly) {
      trailing = const SizedBox.shrink();
    } else if (status == _Status.allowed) {
      final green = ZColors.isDark ? const Color(0xFF7FD1A3) : ZColors.success;
      trailing = Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check_circle_rounded, size: 18, color: green),
        const SizedBox(width: 4),
        Text(context.tr('Allowed', 'تمام'),
            style: ZType.ui(size: 13, weight: FontWeight.w700, color: green)),
      ]);
    } else if (status == _Status.denied) {
      trailing = Text(context.tr('Not now', 'مش دلوقتي'),
          style: ZType.ui(size: 13, weight: FontWeight.w600, color: scheme.onSurfaceVariant));
    } else {
      trailing = FilledButton(
        onPressed: onAllow,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 18),
        ),
        child: Text(context.tr('Allow', 'اسمحي')),
      );
    }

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
                    trailing,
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
