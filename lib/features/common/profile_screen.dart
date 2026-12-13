// lib/features/common/profile_screen.dart
//
// Editable profile with photo (requirement B) + settings (theme, language).
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/widgets.dart';
import '../../models/app_user.dart';
import '../../models/artist.dart';
import '../../providers/session_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/storage_service.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final settings = context.watch<SettingsProvider>();
    final user = session.user;
    if (user == null) return const Scaffold(body: SkeletonList());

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
                        Text(user.name,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(user.email, style: TextStyle(color: Theme.of(context).hintColor)),
                        const SizedBox(height: 6),
                        Chip(label: Text(roleLabel), visualDensity: VisualDensity.compact),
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
          if (user.role == UserRole.artist) const _ArtistProfileCard(),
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
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode)),
                      ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto)),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode)),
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
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: session.signOut,
            icon: const Icon(Icons.logout),
            label: Text(context.tr('Sign out', 'تسجيل خروج')),
          ),
        ],
      ),
    );
  }
}

/// Artists only: how complete their public profile is + link to edit it.
/// Reads the live artist profile from ArtistScope's StreamProvider.
class _ArtistProfileCard extends StatelessWidget {
  const _ArtistProfileCard();

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<ArtistProfile>>();
    final p = live.data;
    final steps = p == null
        ? const <(bool, String, String)>[]
        : [
            (p.bio.trim().length >= 20, 'Bio', 'نبذة'),
            (p.services.isNotEmpty, 'Services & prices', 'الخدمات والأسعار'),
            (p.occasions.isNotEmpty, 'Occasions', 'المناسبات'),
            (p.areas.isNotEmpty, 'Areas', 'المناطق'),
            (p.lat != null, 'Location', 'الموقع'),
            (p.portfolioCount >= 3, '3+ portfolio photos', '٣ صور أعمال أو أكتر'),
          ];
    final done = steps.where((s) => s.$1).length;
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/artist/profile/edit'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: live.isLoading
                ? const Skeleton(height: 60)
                : live.error != null
                    ? Text(live.error.toString(), style: TextStyle(color: scheme.error))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.storefront_outlined, color: scheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(context.tr('Artist profile', 'بروفايل الأرتست'),
                                    style: const TextStyle(fontWeight: FontWeight.w800)),
                              ),
                              if (p!.verified)
                                Chip(
                                  avatar: const Icon(Icons.verified, size: 16),
                                  label: Text(context.tr('Verified', 'موثّقة')),
                                  visualDensity: VisualDensity.compact,
                                )
                              else
                                Chip(
                                  label: Text(context.tr('Pending verification', 'مستنية التوثيق')),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: steps.isEmpty ? 0 : done / steps.length,
                            borderRadius: BorderRadius.circular(4),
                            minHeight: 6,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            done == steps.length
                                ? context.tr('Complete – clients can find you',
                                    'كامل – العميلات يقدروا يلاقوكي')
                                : context.tr('$done of ${steps.length} done · tap to finish',
                                    '$done من ${steps.length} · دوسي عشان تكمّلي'),
                            style: TextStyle(color: Theme.of(context).hintColor),
                          ),
                          if (done < steps.length) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final s in steps.where((s) => !s.$1))
                                  Chip(
                                    avatar: const Icon(Icons.radio_button_unchecked, size: 14),
                                    label: Text(context.tr(s.$2, s.$3)),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}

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
  late String? _city = _user.city;
  late String? _photoUrl = _user.photoUrl;
  bool _uploading = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _changePhoto(ImageSource source) async {
    final file = await StorageService.pick(source, maxWidth: 800);
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final url = await StorageService.upload(file, 'users/${_user.uid}/avatar');
      setState(() => _photoUrl = url);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<SessionProvider>().updateProfile(
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            city: _city,
            photoUrl: _photoUrl,
          );
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Edit profile', 'تعديل الحساب'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: Stack(
                children: [
                  Avatar(url: _photoUrl, name: _name.text, radius: 52),
                  if (_uploading)
                    const Positioned.fill(child: Center(child: CircularProgressIndicator())),
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: PopupMenuButton<ImageSource>(
                      onSelected: _changePhoto,
                      itemBuilder: (_) => [
                        PopupMenuItem(value: ImageSource.camera, child: Text(context.tr('Camera', 'الكاميرا'))),
                        PopupMenuItem(value: ImageSource.gallery, child: Text(context.tr('Gallery', 'المعرض'))),
                      ],
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: context.tr('Name', 'الاسم')),
              validator: (v) => (v == null || v.trim().length < 2)
                  ? context.trRead('Enter your name', 'اكتبي اسمك')
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: context.tr('Phone', 'الموبايل'), hintText: '01xxxxxxxxx'),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                return RegExp(r'^01[0125][0-9]{8}$').hasMatch(v.trim())
                    ? null
                    : context.trRead('Egyptian mobile: 01xxxxxxxxx', 'رقم مصري: 01xxxxxxxxx');
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _city,
              decoration: InputDecoration(labelText: context.tr('Area', 'المنطقة')),
              items: [for (final a in Areas.all) DropdownMenuItem(value: a, child: Text(a))],
              onChanged: (v) => setState(() => _city = v),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving || _uploading ? null : _save,
              child: Text(context.tr('Save', 'حفظ')),
            ),
          ],
        ),
      ),
    );
  }
}
