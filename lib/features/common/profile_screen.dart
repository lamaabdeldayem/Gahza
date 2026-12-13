// lib/features/common/profile_screen.dart

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/gahza_ui.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/validators.dart';
import '../../dev/dev_seed.dart';
import '../../models/app_user.dart';
import '../../providers/session_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/storage_service.dart';

// ==========================================
// PROFILE SCREEN
// ==========================================

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final settings = context.watch<SettingsProvider>();
    final user = session.user;

    if (user == null) {
      return Scaffold(backgroundColor: ZColors.porcelain, body: SkeletonList());
    }

    final roleLabel = switch (user.role) {
      UserRole.client => context.tr('Client', 'عميلة'),
      UserRole.artist => context.tr('Artist', 'أرتست'),
      UserRole.admin => context.tr('Admin', 'أدمن'),
    };

    Future<void> signOut() async {
      try {
        await session.signOut();
      } catch (e) {
        if (context.mounted) showSnack(context, AuthService.messageFor(e), error: true);
      }
    }

    return Scaffold(
      backgroundColor: ZColors.porcelain,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              // ------------------------------------------------ header
              GahzaHeaderShell(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(context.tr('Profile', 'حسابي'),
                            style: ZType.ui(size: 13, weight: FontWeight.w700, color: kHeaderSoft)),
                        const Spacer(),
                        HeaderIconButton(
                          icon: Icons.edit_outlined,
                          tooltip: context.tr('Edit profile', 'تعديل الحساب'),
                          onTap: () => context.push('/profile/edit'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(color: ZColors.pinkLight, shape: BoxShape.circle),
                          child: Avatar(url: user.photoUrl, name: user.name, radius: 36),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(user.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: ZType.display(size: 28, color: Colors.white).copyWith(height: 1.05)),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: ZColors.pinkLight.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(roleLabel,
                                    style: ZType.ui(size: 11.5, weight: FontWeight.w700, color: ZColors.pinkLight)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // -------------------------------------- artist
                    if (user.role == UserRole.artist) ...[
                      GahzaCard(
                        padding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            GahzaLabel(context.tr('Your studio', 'الاستوديو بتاعك'), icon: Icons.storefront_outlined),
                            GahzaTile(
                              icon: Icons.brush_outlined,
                              title: context.tr('Services, prices & areas', 'الخدمات والأسعار والمناطق'),
                              subtitle: context.tr('What clients can book', 'اللي العملاء يقدروا يحجزوه'),
                              onTap: () => context.push('/artist/onboarding'),
                            ),
                            // DEBUG ONLY: sample services + portfolio photos so
                            // the artist shows up in Discover with a cover photo.
                            if (kDebugMode)
                              GahzaTile(
                                icon: Icons.science_outlined,
                                title: 'Add demo portfolio photos (debug)',
                                subtitle: '3 photos + cover; fills only empty fields',
                                onTap: () async {
                                  try {
                                    await seedDemoArtist(user.uid);
                                    if (context.mounted) {
                                      showSnack(context, 'Demo photos added. Check Discover as a client.');
                                    }
                                  } catch (e) {
                                    if (context.mounted) showSnack(context, e.toString(), error: true);
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                      GahzaCard(
                        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                        child: Column(
                          children: [
                            GahzaTile(
                              icon: Icons.photo_library_outlined,
                              title: 'Open portfolio',
                              subtitle: 'Manage photos and AI style tags',
                              onTap: () => context.push('/artist/portfolio'),
                            ),
                            GahzaTile(
                              icon: Icons.rate_review_outlined,
                              title: 'AI review summary',
                              subtitle: 'View the stored artist summary',
                              onTap: () => context.push(
                                '/part3/review-summary?artistId=${Uri.encodeComponent(user.uid)}',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    GahzaCard(
                      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                      child: GahzaTile(
                        icon: Icons.auto_awesome,
                        title: 'Part 3 feature testing',
                        subtitle: 'Portfolio, matcher, brief, review summary and Gemini',
                        onTap: () => context.push('/part3-test'),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ------------------------------------ settings
                    GahzaCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GahzaLabel(context.tr('Settings', 'الإعدادات'), icon: Icons.tune_rounded),
                          GahzaTile(
                            icon: Icons.dark_mode_outlined,
                            title: context.tr('Theme', 'الثيم'),
                            trailing: SegmentedButton<ThemeMode>(
                              showSelectedIcon: false,
                              style: const ButtonStyle(visualDensity: VisualDensity.compact),
                              segments: const [
                                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode, size: 18)),
                                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto, size: 18)),
                                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode, size: 18)),
                              ],
                              selected: {settings.themeMode},
                              onSelectionChanged: (s) => settings.setThemeMode(s.first),
                            ),
                          ),
                          GahzaTile(
                            icon: Icons.translate_rounded,
                            title: context.tr('Language', 'اللغة'),
                            trailing: SegmentedButton<String>(
                              showSelectedIcon: false,
                              style: const ButtonStyle(visualDensity: VisualDensity.compact),
                              segments: const [
                                ButtonSegment(value: 'en', label: Text('EN')),
                                ButtonSegment(value: 'ar', label: Text('ع')),
                              ],
                              selected: {settings.languageCode},
                              onSelectionChanged: (s) => settings.setLanguage(s.first),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ------------------------------------- sign out
                    GahzaCard(
                      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                      child: GahzaTile(
                        icon: Icons.logout_rounded,
                        title: context.tr('Sign out', 'تسجيل خروج'),
                        danger: true,
                        onTap: signOut,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// EDIT PROFILE SCREEN
// ==========================================

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();

  late final AppUser _user = context.read<SessionProvider>().user!;

  late final _name = TextEditingController(text: _user.name);

  late final _phone = TextEditingController(text: _user.phone ?? '');

  late String? _city = Areas.all.contains(_user.city) ? _user.city : null;

  late String? _photoUrl = _user.photoUrl;

  XFile? _selectedPhoto;

  bool _uploading = false;
  bool _saving = false;
  bool _picking = false;

  double _uploadProgress = 0.0;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();

    super.dispose();
  }

  // ==========================================
  // SELECT PROFILE PHOTO
  // ==========================================

  Future<void> _changePhoto(ImageSource source) async {
    if (_uploading || _saving || _picking) return;

    setState(() => _picking = true);

    try {
      final file = await StorageService.pick(source, maxWidth: 800);

      if (file == null || !mounted) return;

      setState(() {
        _selectedPhoto = file;
        _uploadProgress = 0.0;
      });
    } catch (e) {
      if (mounted) {
        showSnack(context, AuthService.messageFor(e), error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _picking = false);
      }
    }
  }

  // ==========================================
  // SAVE PROFILE
  // ==========================================

  Future<void> _save() async {
    if (_saving || _uploading || _picking) return;

    if (!_form.currentState!.validate()) return;

    final session = context.read<SessionProvider>();

    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final city = _city;
    final selectedPhoto = _selectedPhoto;

    setState(() => _saving = true);

    try {
      if (session.uid != _user.uid) {
        throw StateError('The user session has changed.');
      }

      String? newPhotoUrl = _photoUrl;

      // Upload only if a new photo was selected.
      if (selectedPhoto != null) {
        setState(() {
          _uploading = true;
          _uploadProgress = 0.0;
        });

        newPhotoUrl = await StorageService.uploadAvatar(
          selectedPhoto,
          _user.uid,
          onProgress: (progress) {
            if (mounted) {
              setState(() {
                _uploadProgress = progress;
              });
            }
          },
        );

        if (mounted) {
          setState(() => _uploading = false);
        }
      }

      if (session.uid != _user.uid) {
        throw StateError('The user session has changed.');
      }

      // Save updated profile information.
      await session.updateProfile(
        name: name,
        phone: phone,
        city: city,
        photoUrl: newPhotoUrl,
      );

      // Refresh a potentially cached profile image.
      if (newPhotoUrl != null && selectedPhoto != null) {
        await NetworkImage(newPhotoUrl).evict();
      }

      if (!mounted) return;

      setState(() {
        _photoUrl = newPhotoUrl;
        _selectedPhoto = null;
      });

      showSnack(
        context,
        context.trRead(
          'Profile updated successfully.',
          'تم تحديث الحساب بنجاح.',
        ),
      );

      context.pop();
    } catch (e) {
      if (mounted) {
        showSnack(context, AuthService.messageFor(e), error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _uploading = false;
        });
      }
    }
  }

  // ==========================================
  // BUILD EDIT PROFILE UI (Gahza design)
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _uploading || _picking;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: ZColors.porcelain,
        body: Form(
          key: _form,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        GahzaHeader(
                          title: context.isAr ? const ['عدّلي ', 'حسابك', '.'] : const ['Edit your ', 'profile', '.'],
                          onBack: _saving ? null : () => context.canPop() ? context.pop() : context.go('/splash'),
                          child: Center(child: _photo(context)),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          child: GahzaCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                GahzaLabel(context.tr('Your details', 'بياناتك'), icon: Icons.person_outline_rounded),
                                if (_user.email.isNotEmpty) ...[
                                  TextFormField(
                                    initialValue: _user.email,
                                    readOnly: true,
                                    enabled: false,
                                    decoration: InputDecoration(
                                      labelText: context.tr('Email', 'الإيميل'),
                                      prefixIcon: const Icon(Icons.mail_outline_rounded),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                TextFormField(
                                  controller: _name,
                                  enabled: !_saving,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: InputDecoration(
                                    labelText: context.tr('Name', 'الاسم'),
                                    prefixIcon: const Icon(Icons.badge_outlined),
                                  ),
                                  validator: (v) => Validators.isValidName(v)
                                      ? null
                                      : context.trRead('Enter a valid name', 'اكتبي اسم صحيح'),
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _phone,
                                  enabled: !_saving,
                                  keyboardType: TextInputType.phone,
                                  maxLength: 11,
                                  decoration: InputDecoration(
                                    labelText: context.tr('Phone', 'الموبايل'),
                                    hintText: '01XXXXXXXXX',
                                    counterText: '',
                                    prefixIcon: const Icon(Icons.phone_outlined),
                                  ),
                                  validator: (v) => Validators.isValidPhone(v)
                                      ? null
                                      : context.trRead(
                                          'Enter a valid Egyptian phone number',
                                          'اكتبي رقم موبايل مصري صحيح',
                                        ),
                                ),
                                const SizedBox(height: 14),
                                DropdownButtonFormField<String>(
                                  initialValue: _city,
                                  decoration: InputDecoration(
                                    labelText: context.tr('Area', 'المنطقة'),
                                    prefixIcon: const Icon(Icons.place_outlined),
                                  ),
                                  items: [
                                    for (final a in Areas.all) DropdownMenuItem(value: a, child: Text(a)),
                                  ],
                                  onChanged: _saving ? null : (v) => setState(() => _city = v),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  GahzaBottomBar(
                    child: GahzaPrimaryButton(
                      label: context.tr('Save', 'حفظ'),
                      busy: _saving,
                      busyLabel: _uploading
                          ? context.tr('Uploading photo… ${(_uploadProgress * 100).round()}%',
                              'جاري رفع الصورة… ${(_uploadProgress * 100).round()}%')
                          : context.tr('Saving…', 'جاري الحفظ…'),
                      onPressed: busy ? null : _save,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Big round photo in the header with a camera button and upload ring.
  Widget _photo(BuildContext context) {
    final busy = _saving || _uploading || _picking;
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: ZColors.pinkLight, shape: BoxShape.circle),
              child: _selectedPhoto != null
                  ? CircleAvatar(
                      radius: 52,
                      // On web the picked file's path is a blob: URL.
                      backgroundImage: kIsWeb
                          ? NetworkImage(_selectedPhoto!.path)
                          : FileImage(File(_selectedPhoto!.path)) as ImageProvider,
                    )
                  : Avatar(url: _photoUrl, name: _name.text, radius: 52),
            ),
            if (_uploading)
              Positioned.fill(
                child: CircularProgressIndicator(
                  value: _uploadProgress,
                  strokeWidth: 3,
                  color: ZColors.pinkLight,
                ),
              ),
            PositionedDirectional(
              end: -2,
              bottom: -2,
              child: PopupMenuButton<ImageSource>(
                enabled: !busy,
                tooltip: context.tr('Change photo', 'غيّري الصورة'),
                onSelected: _changePhoto,
                itemBuilder: (_) => [
                  if (!kIsWeb)
                    PopupMenuItem(value: ImageSource.camera, child: Text(context.tr('Camera', 'الكاميرا'))),
                  PopupMenuItem(value: ImageSource.gallery, child: Text(context.tr('Gallery', 'المعرض'))),
                ],
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: ZColors.rosewood,
                    shape: BoxShape.circle,
                    border: Border.all(color: ZColors.aubergine, width: 3),
                  ),
                  child: const Icon(Icons.photo_camera_rounded, size: 17, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
        if (_selectedPhoto != null && !_saving)
          TextButton(
            onPressed: () => setState(() => _selectedPhoto = null),
            style: TextButton.styleFrom(foregroundColor: ZColors.pinkLight),
            child: Text(context.tr('Keep the old photo', 'خلّي الصورة القديمة')),
          ),
      ],
    );
  }
}
