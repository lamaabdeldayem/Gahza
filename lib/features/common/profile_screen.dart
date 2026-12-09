// lib/features/common/profile_screen.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/widgets.dart';
import '../../core/validators.dart';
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
      return const Scaffold(body: SkeletonList());
    }

    final roleLabel = switch (user.role) {
      UserRole.client => context.tr('Client', 'عميلة'),
      UserRole.artist => context.tr('Artist', 'أرتست'),
      UserRole.admin => context.tr('Admin', 'أدمن'),
    };

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Profile', 'حسابي'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Avatar(url: user.photoUrl, name: user.name, radius: 34),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          user.email,
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                        if (user.phone != null && user.phone!.isNotEmpty)
                          Text(
                            user.phone!,
                            style: TextStyle(
                              color: Theme.of(context).hintColor,
                            ),
                          ),
                        const SizedBox(height: 6),
                        Chip(
                          label: Text(roleLabel),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Edit', 'تعديل'),
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => context.push('/profile/edit'),
                  ),
                ],
              ),
            ),
          ),

          SectionTitle(context.tr('Settings', 'الإعدادات')),

          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.dark_mode_outlined),
                  title: Text(context.tr('Theme', 'الثيم')),
                  trailing: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (s) => settings.setThemeMode(s.first),
                  ),
                ),

                const Divider(height: 1),

                ListTile(
                  leading: const Icon(Icons.translate),
                  title: Text(context.tr('Language', 'اللغة')),
                  trailing: SegmentedButton<String>(
                    showSelectedIcon: false,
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

          const SizedBox(height: 16),

          if (user.role == UserRole.artist) ...[
            OutlinedButton.icon(
              onPressed: () => context.push('/artist/portfolio'),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Open portfolio'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.push(
                '/part3/review-summary?artistId=${Uri.encodeComponent(user.uid)}',
              ),
              icon: const Icon(Icons.rate_review_outlined),
              label: const Text('AI review summary'),
            ),
          ],

          OutlinedButton.icon(
            onPressed: () => context.push('/part3-test'),
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Part 3 feature testing'),
          ),

          const SizedBox(height: 24),

          OutlinedButton.icon(
            onPressed: () async {
              try {
                await session.signOut();
              } catch (e) {
                if (!context.mounted) return;

                showSnack(context, AuthService.messageFor(e), error: true);
              }
            },
            icon: const Icon(Icons.logout),
            label: Text(context.tr('Sign out', 'تسجيل خروج')),
          ),
        ],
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
  // BUILD EDIT PROFILE UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('Edit profile', 'تعديل الحساب')),
          automaticallyImplyLeading: !_saving,
        ),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // ---------------- PROFILE PHOTO
              Center(
                child: Stack(
                  children: [
                    if (_selectedPhoto != null)
                      CircleAvatar(
                        radius: 52,
                        backgroundImage: FileImage(File(_selectedPhoto!.path)),
                      )
                    else
                      Avatar(url: _photoUrl, name: _name.text, radius: 52),

                    if (_uploading)
                      Positioned.fill(
                        child: Center(
                          child: CircularProgressIndicator(
                            value: _uploadProgress,
                          ),
                        ),
                      ),

                    PositionedDirectional(
                      end: 0,
                      bottom: 0,
                      child: PopupMenuButton<ImageSource>(
                        enabled: !_saving && !_uploading && !_picking,
                        onSelected: _changePhoto,
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: ImageSource.camera,
                            child: Text(context.tr('Camera', 'الكاميرا')),
                          ),
                          PopupMenuItem(
                            value: ImageSource.gallery,
                            child: Text(context.tr('Gallery', 'المعرض')),
                          ),
                        ],
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          child: const Icon(
                            Icons.camera_alt,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (_selectedPhoto != null && !_saving)
                TextButton(
                  onPressed: () {
                    setState(() => _selectedPhoto = null);
                  },
                  child: Text(
                    context.tr('Cancel photo change', 'إلغاء تغيير الصورة'),
                  ),
                ),

              const SizedBox(height: 24),

              // ---------------- UPLOAD PROGRESS
              if (_uploading) ...[
                LinearProgressIndicator(value: _uploadProgress),
                const SizedBox(height: 8),
                Center(child: Text('${(_uploadProgress * 100).round()}%')),
                const SizedBox(height: 16),
              ],

              // ---------------- NAME
              TextFormField(
                controller: _name,
                enabled: !_saving,
                decoration: InputDecoration(
                  labelText: context.tr('Name', 'الاسم'),
                ),
                validator: (v) => Validators.isValidName(v)
                    ? null
                    : context.trRead('Enter a valid name', 'اكتبي اسم صحيح'),
              ),

              const SizedBox(height: 14),

              // ---------------- PHONE
              TextFormField(
                controller: _phone,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                maxLength: 11,
                decoration: InputDecoration(
                  labelText: context.tr('Phone', 'الموبايل'),
                  hintText: '01XXXXXXXXX',
                  counterText: '',
                ),
                validator: (v) => Validators.isValidPhone(v)
                    ? null
                    : context.trRead(
                        'Enter a valid Egyptian phone number',
                        'اكتبي رقم موبايل مصري صحيح',
                      ),
              ),

              const SizedBox(height: 14),

              // ---------------- AREA
              DropdownButtonFormField<String>(
                initialValue: _city,
                decoration: InputDecoration(
                  labelText: context.tr('Area', 'المنطقة'),
                ),
                items: [
                  for (final a in Areas.all)
                    DropdownMenuItem(value: a, child: Text(a)),
                ],
                onChanged: _saving ? null : (v) => setState(() => _city = v),
              ),

              const SizedBox(height: 24),

              // ---------------- SAVE BUTTON
              FilledButton(
                onPressed: _saving || _uploading || _picking ? null : _save,
                child: _saving
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            _uploading
                                ? context.tr(
                                    'Uploading photo...',
                                    'جاري رفع الصورة...',
                                  )
                                : context.tr('Saving...', 'جاري الحفظ...'),
                          ),
                        ],
                      )
                    : Text(context.tr('Save', 'حفظ')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
