// lib/features/artist/artist_onboarding_screen.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'studio_location_picker.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/gahza_ui.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../client/artist_widgets.dart' show PillChoice;
import '../../models/app_user.dart';
import '../../models/artist.dart';
import '../../providers/session_provider.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';

class ArtistOnboardingScreen extends StatefulWidget {
  const ArtistOnboardingScreen({super.key});

  @override
  State<ArtistOnboardingScreen> createState() => _ArtistOnboardingScreenState();
}

class _ArtistOnboardingScreenState extends State<ArtistOnboardingScreen> {
  final _form = GlobalKey<FormState>();

  final _businessName = TextEditingController();
  final _bio = TextEditingController();
  /// Travel fee per chosen area ("Zamalek → 500").
  final Map<String, TextEditingController> _fees = {};

  TextEditingController _feeFor(String area) =>
      _fees.putIfAbsent(area, () => TextEditingController());

  final Set<String> _selectedAreas = {};
  final Map<String, ArtistService> _services = {};

  GeoPoint? _location;

  bool _loading = true;
  bool _saving = false;
  bool _locating = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _businessName.dispose();
    _bio.dispose();
    for (final c in _fees.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ==========================================
  // LOAD EXISTING ARTIST PROFILE
  // ==========================================

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final session = context.read<SessionProvider>();
      final uid = session.uid;

      if (uid == null || session.role != UserRole.artist) {
        throw StateError('Artist account required.');
      }

      final doc = await Db.artists.doc(uid).get();
      // Exact studio pin (owner-only); the public doc holds a rounded one.
      GeoPoint? exact;
      try {
        exact = (await Db.studio(uid).get()).data()?['location'] as GeoPoint?;
      } catch (_) {}

      if (!mounted) return;

      if (doc.exists) {
        final profile = ArtistProfile.fromDoc(doc);

        _businessName.text = profile.displayName;
        _bio.text = profile.bio;

        for (final area in profile.areas) {
          final fee = profile.areaFees[area] ?? profile.travelFee;
          _feeFor(area).text = fee.round().toString();
        }

        _selectedAreas
          ..clear()
          ..addAll(profile.areas);

        _services
          ..clear()
          ..addEntries(
            profile.services.map((service) => MapEntry(service.id, service)),
          );

        if (exact != null) {
          _location = exact;
        } else if (profile.lat != null && profile.lng != null) {
          _location = GeoPoint(profile.lat!, profile.lng!);
        }
      } else {
        _businessName.text = session.user?.name ?? '';
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = AuthService.messageFor(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ==========================================
  // GPS BASE LOCATION
  // ==========================================

  /// Opens the map so the artist pins where clients can visit them.
  Future<void> _getLocation() async {
    if (_locating || _saving) return;
    setState(() => _locating = true);
    try {
      final picked = await StudioLocationPicker.open(
        context,
        initial: _location == null ? null : LatLng(_location!.latitude, _location!.longitude),
      );
      if (picked != null && mounted) {
        setState(() => _location = GeoPoint(picked.latitude, picked.longitude));
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  // ==========================================
  // ADD OR EDIT SERVICE
  // ==========================================

  Future<void> _editService(ServiceTemplate template) async {
    if (_saving) return;

    final result = await showModalBottomSheet<ArtistService>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: ZColors.porcelain,
      builder: (_) => _ServiceEditorDialog(
        template: template,
        existing: _services[template.id],
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      _services[result.id] = result;
    });
  }

  /// "Other": a service that isn't in the list, named by the artist. Its id
  /// is its name, so bookings that only keep the id still read well.
  Future<void> _editCustomService(ServiceCategory category, [ArtistService? existing]) async {
    if (_saving) return;

    final result = await showModalBottomSheet<ArtistService>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: ZColors.porcelain,
      builder: (_) => _ServiceEditorDialog(
        template: ServiceTemplate(existing?.id ?? '', category, '', '', existing?.minutes ?? 60),
        existing: existing,
        custom: true,
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      if (existing != null) _services.remove(existing.id);
      var id = result.name;
      for (var n = 2; _services.containsKey(id) || ServiceTemplate.byId(id) != null; n++) {
        id = '${result.name} ($n)';
      }
      _services[id] = ArtistService(
        id: id,
        name: result.name,
        category: category,
        priceMin: result.priceMin,
        priceMax: result.priceMax,
        minutes: result.minutes,
      );
    });
  }

  bool _isCustom(ArtistService s) => ServiceTemplate.byId(s.id) == null;

  // ==========================================
  // SAVE ARTIST PROFILE
  // ==========================================

  Future<void> _save() async {
    if (_saving || _locating || _loading) return;

    if (!_form.currentState!.validate()) return;

    if (_selectedAreas.isEmpty) {
      showSnack(context, context.trRead('Select at least one area you work in.', 'اختاري منطقة واحدة على الأقل.'), error: true);
      return;
    }

    if (_services.isEmpty) {
      showSnack(context, context.trRead('Add at least one service.', 'ضيفي خدمة واحدة على الأقل.'), error: true);
      return;
    }

    if (_location == null) {
      showSnack(context, context.trRead('Pin where clients can visit you on the map.', 'حددي مكان الاستوديو على الخريطة.'), error: true);
      return;
    }

    final session = context.read<SessionProvider>();
    final uid = session.uid;

    if (uid == null || session.role != UserRole.artist) {
      return;
    }

    final fees = <String, double>{
      for (final area in _selectedAreas) area: double.tryParse(_feeFor(area).text.trim()) ?? 0,
    };

    setState(() => _saving = true);

    try {
      final data = <String, dynamic>{
        'displayName': _businessName.text.trim(),
        'bio': _bio.text.trim(),
        'areas': _selectedAreas.toList(),
        'areaFees': fees,
        'travelFee': fees.isEmpty ? 0.0 : fees.values.reduce((a, b) => a < b ? a : b),
        'services': _services.values.map((service) => service.toMap()).toList(),
        'location': ArtistProfile.publicPin(_location!.latitude, _location!.longitude),
        'baseLocation': ArtistProfile.publicPin(_location!.latitude, _location!.longitude),
        'onboardingCompleted': true,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final ref = Db.artists.doc(uid);
      final studioRef = Db.studio(uid);

      // Preserve existing profile information.
      // Only supply default fields if no document exists.
      await Db.fs.runTransaction((transaction) async {
        final doc = await transaction.get(ref);

        transaction.set(studioRef, {
          'location': _location,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (doc.exists) {
          transaction.update(ref, data);
        } else {
          transaction.set(ref, {
            ...data,
            'photoUrl': session.user?.photoUrl,
            'occasions': OccasionType.all.map((o) => o.id).toList(),
            'styleTags': <String>[],
            'blockedDates': <String>[],
            'rating': 0,
            'reviewCount': 0,
            'verified': false,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });

      if (!mounted || session.uid != uid) return;

      session.markArtistOnboardingSaved(uid);

      showSnack(
        context,
        context.trRead(
          'Artist profile saved successfully.',
          'تم حفظ بيانات الأرتست بنجاح.',
        ),
      );

      context.go('/artist/requests');
    } catch (e) {
      if (mounted) {
        showSnack(context, AuthService.messageFor(e), error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  // ==========================================
  // UI (Gahza design)
  // ==========================================

  /// Steps done out of 4 (shown as a progress bar in the header).
  int get _stepsDone => [
        _businessName.text.trim().length >= 2 && _bio.text.trim().isNotEmpty,
        _selectedAreas.isNotEmpty,
        _services.isNotEmpty,
        _location != null,
      ].where((done) => done).length;

  Future<void> _signOut() async {
    try {
      await context.read<SessionProvider>().signOut();
    } catch (e) {
      if (mounted) showSnack(context, AuthService.messageFor(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: ZColors.porcelain,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        backgroundColor: ZColors.porcelain,
        appBar: AppBar(),
        body: ErrorState(error: _loadError!, onRetry: _loadProfile),
      );
    }

    final requiresOnboarding = context.watch<SessionProvider>().requiresArtistOnboarding;
    final done = _stepsDone;

    return PopScope(
      canPop: !_saving && !requiresOnboarding,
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
                          title: requiresOnboarding
                              ? (context.isAr ? const ['جهّزي ', 'الاستوديو', ' بتاعك.'] : const ['Set up your ', 'studio', '.'])
                              : (context.isAr ? const ['عدّلي ', 'خدماتك', '.'] : const ['Edit your ', 'services', '.']),
                          subtitle: context.tr(
                            'Clients see this on your profile and use it to book you. You can change it any time.',
                            'العملاء بيشوفوا ده في صفحتك وبيحجزوا على أساسه. تقدري تغيريه في أي وقت.',
                          ),
                          // During required setup, back leaves the account (signs out
                          // to Welcome); the router won't let an unfinished artist in.
                          onBack: _saving
                              ? null
                              : requiresOnboarding
                                  ? _signOut
                                  : () => context.canPop() ? context.pop() : context.go('/artist/profile'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: done / 4,
                                  minHeight: 6,
                                  color: ZColors.pinkLight,
                                  backgroundColor: Colors.white.withValues(alpha: 0.15),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                context.tr('$done of 4 done', '$done من 4 خلصوا'),
                                style: ZType.ui(size: 12, weight: FontWeight.w600, color: kHeaderSoft),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _aboutCard(context),
                              const SizedBox(height: 12),
                              _areasCard(context),
                              const SizedBox(height: 12),
                              _servicesCard(context),
                              const SizedBox(height: 12),
                              _locationCard(context),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  GahzaBottomBar(
                    child: GahzaPrimaryButton(
                      label: requiresOnboarding
                          ? context.tr('Save and start', 'احفظي وابدأي')
                          : context.tr('Save changes', 'احفظي التعديلات'),
                      busy: _saving,
                      busyLabel: context.tr('Saving…', 'جاري الحفظ…'),
                      onPressed: _locating ? null : _save,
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

  Widget _aboutCard(BuildContext context) => GahzaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GahzaLabel(context.tr('About you', 'عنك'), icon: Icons.storefront_outlined),
            TextFormField(
              controller: _businessName,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.tr('Name or studio name', 'الاسم أو اسم الاستوديو'),
                prefixIcon: const Icon(Icons.badge_outlined),
              ),
              validator: (value) => Validators.isValidName(value)
                  ? null
                  : context.trRead('Enter a valid name.', 'اكتبي اسم صحيح.'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _bio,
              enabled: !_saving,
              minLines: 3,
              maxLines: 5,
              maxLength: 500,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.tr('Short bio', 'نبذة قصيرة'),
                hintText: context.tr('Your experience and the looks you love doing.',
                    'خبرتك واللوكات اللي بتحبي تعمليها.'),
                alignLabelWithHint: true,
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? context.trRead('Write a short bio.', 'اكتبي نبذة قصيرة.')
                  : null,
            ),
          ],
        ),
      );

  Widget _areasCard(BuildContext context) => GahzaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GahzaLabel(context.tr('Where you work', 'بتشتغلي فين'), icon: Icons.map_outlined),
            Text(context.tr('Pick the areas you travel to.', 'اختاري المناطق اللي بتروحيها.'),
                style: ZType.ui(size: 13, color: ZColors.muted)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final area in Areas.all)
                  PillChoice(
                    label: area,
                    selected: _selectedAreas.contains(area),
                    onTap: () {
                      if (_saving) return;
                      setState(() {
                        if (!_selectedAreas.remove(area)) _selectedAreas.add(area);
                      });
                    },
                  ),
              ],
            ),
            if (_selectedAreas.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(context.tr('Travel fee to each area', 'مصاريف الانتقال لكل منطقة'),
                  style: ZType.ui(size: 14, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                context.tr('Clients see the fee for their area. Put 0 if it is free.',
                    'العميلة بتشوف مصاريف منطقتها. اكتبي 0 لو مجاناً.'),
                style: ZType.ui(size: 12.5, color: ZColors.muted),
              ),
              for (final area in Areas.all.where(_selectedAreas.contains))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(area, style: ZType.ui(size: 14, weight: FontWeight.w600))),
                      SizedBox(
                        width: 140,
                        child: TextFormField(
                          controller: _feeFor(area),
                          enabled: !_saving,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: '0',
                            suffixText: 'EGP',
                            isDense: true,
                          ),
                          validator: (value) {
                            final fee = double.tryParse(value?.trim() ?? '');
                            return fee == null || fee < 0
                                ? context.trRead('Enter 0 or more', 'اكتبي 0 أو أكتر')
                                : null;
                          },
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );

  Widget _servicesCard(BuildContext context) {
    final arabic = context.isAr;
    return GahzaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GahzaLabel(
            context.tr('Services & prices', 'الخدمات والأسعار'),
            icon: Icons.brush_outlined,
            trailing: _services.isEmpty
                ? null
                : Text(context.tr('${_services.length} added', '${_services.length} مضافة'),
                    style: ZType.ui(size: 12, weight: FontWeight.w700, color: ZColors.rosewood)),
          ),
          Text(
            context.tr('Add what you offer with a price range and how long it takes.',
                'ضيفي اللي بتقدميه بسعر من-إلى والوقت اللي بياخده.'),
            style: ZType.ui(size: 13, color: ZColors.muted),
          ),
          for (final category in ServiceCategory.values) ...[
            const SizedBox(height: 14),
            Text(
              category == ServiceCategory.makeup ? context.tr('Makeup', 'ميكب') : context.tr('Hair', 'شعر'),
              style: ZType.display(size: 20),
            ),
            const SizedBox(height: 4),
            for (final template in ServiceTemplate.all.where((s) => s.category == category))
              _serviceRow(context, template, arabic),
            for (final custom in _services.values.where((s) => s.category == category && _isCustom(s)))
              _serviceRow(
                context,
                ServiceTemplate(custom.id, category, custom.name, custom.name, custom.minutes),
                arabic,
                onEdit: () => _editCustomService(category, custom),
              ),
            _otherRow(context, category),
          ],
        ],
      ),
    );
  }

  /// "+ Other makeup/hair service" at the end of each group.
  Widget _otherRow(BuildContext context, ServiceCategory category) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: OutlinedButton.icon(
          onPressed: _saving ? null : () => _editCustomService(category),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: ZColors.rosewood,
            side: BorderSide(color: ZColors.lineStrong, style: BorderStyle.solid),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(category == ServiceCategory.makeup
              ? context.tr('Other makeup service', 'خدمة ميكب تانية')
              : context.tr('Other hair service', 'خدمة شعر تانية')),
        ),
      );

  Widget _serviceRow(BuildContext context, ServiceTemplate template, bool arabic, {VoidCallback? onEdit}) {
    final s = _services[template.id];
    final added = s != null;
    final edit = onEdit ?? () => _editService(template);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: added ? ZColors.blush.withValues(alpha: 0.55) : ZColors.porcelain,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: added ? ZColors.pinkLight : ZColors.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _saving ? null : edit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s != null ? s.name : template.label(arabic),
                        style: ZType.ui(size: 14, weight: FontWeight.w700)),
                    Text(
                      s != null
                          ? '${egpRange(s.priceMin, s.priceMax)} · ${s.minutes} ${context.tr('min', 'دقيقة')}'
                          : context.tr('Not added', 'مش مضافة'),
                      style: ZType.ui(size: 12.5, color: added ? ZColors.blushText : ZColors.muted),
                    ),
                  ],
                ),
              ),
              if (added) ...[
                IconButton(
                  tooltip: context.tr('Edit', 'تعديل'),
                  onPressed: _saving ? null : edit,
                  icon: Icon(Icons.edit_outlined, size: 19, color: ZColors.rosewoodDark),
                ),
                IconButton(
                  tooltip: context.tr('Remove', 'شيلي'),
                  onPressed: _saving ? null : () => setState(() => _services.remove(template.id)),
                  icon: Icon(Icons.close_rounded, size: 19, color: ZColors.muted),
                ),
              ] else
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: ZColors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: ZColors.lineStrong),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add_rounded, size: 16, color: ZColors.rosewood),
                        const SizedBox(width: 4),
                        Text(context.tr('Add', 'ضيفي'),
                            style: ZType.ui(size: 12.5, weight: FontWeight.w700, color: ZColors.rosewood)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _locationCard(BuildContext context) => GahzaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GahzaLabel(context.tr('Where clients visit you', 'العملاء يزوروكي فين'), icon: Icons.place_outlined),
            Text(
              context.tr(
                  'Pin your studio or salon on the map. Clients nearby see this spot and how far it is. It is not your live location.',
                  'حددي الاستوديو على الخريطة. العملاء القريبين بيشوفوا المكان ده وبعده قد إيه. ده مش مكانك اللحظي.'),
              style: ZType.ui(size: 13, color: ZColors.muted),
            ),
            const SizedBox(height: 12),
            if (_location != null) ...[
              PinPreviewMap(
                point: LatLng(_location!.latitude, _location!.longitude),
                onTap: _saving ? null : _getLocation,
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: _saving || _locating ? null : _getLocation,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                side: BorderSide(color: ZColors.lineStrong),
                foregroundColor: ZColors.ink,
              ),
              icon: const Icon(Icons.map_outlined, size: 19),
              label: Text(_location == null
                  ? context.tr('Set on map', 'حدديه على الخريطة')
                  : context.tr('Change on map', 'غيّريه على الخريطة')),
            ),
          ],
        ),
      );
}

// ==========================================
// SERVICE EDITOR (bottom sheet)
// ==========================================

class _ServiceEditorDialog extends StatefulWidget {
  const _ServiceEditorDialog({required this.template, this.existing, this.custom = false});

  final ServiceTemplate template;
  final ArtistService? existing;

  /// An "Other" service: the artist types its name.
  final bool custom;

  @override
  State<_ServiceEditorDialog> createState() => _ServiceEditorDialogState();
}

class _ServiceEditorDialogState extends State<_ServiceEditorDialog> {
  final _form = GlobalKey<FormState>();

  late final _name = TextEditingController(
    text: widget.existing?.name ?? widget.template.en,
  );

  late final _minPrice = TextEditingController(
    text: widget.existing?.priceMin.toString() ?? '',
  );

  late final _maxPrice = TextEditingController(
    text: widget.existing?.priceMax.toString() ?? '',
  );

  late final _duration = TextEditingController(
    text: (widget.existing?.minutes ?? widget.template.minutes).toString(),
  );

  @override
  void dispose() {
    _name.dispose();
    _minPrice.dispose();
    _maxPrice.dispose();
    _duration.dispose();
    super.dispose();
  }

  String? _validatePrice(String? value) {
    final price = double.tryParse(value?.trim() ?? '');

    if (price == null || !price.isFinite || price <= 0) {
      return context.trRead('Enter a valid price.', 'اكتبي سعر صحيح.');
    }

    return null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;

    final service = ArtistService(
      id: widget.template.id,
      name: _name.text.trim(),
      category: widget.template.category,
      priceMin: double.parse(_minPrice.text.trim()),
      priceMax: double.parse(_maxPrice.text.trim()),
      minutes: int.parse(_duration.text.trim()),
    );

    Navigator.of(context).pop(service);
  }

  @override
  Widget build(BuildContext context) {
    final arabic = context.isAr;
    return Padding(
      // Keep the fields above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GahzaTitle(
                parts: [
                  widget.existing == null ? context.tr('Add ', 'ضيفي ') : context.tr('Edit ', 'عدّلي '),
                  widget.custom
                      ? (widget.existing?.name ?? context.tr('a service', 'خدمة'))
                      : widget.template.label(arabic),
                ],
                size: 28,
              ),
              const SizedBox(height: 4),
              Text(
                context.tr('Clients see a price range; you send the exact price when they book.',
                    'العميلة بتشوف السعر من-إلى، وإنتي بتبعتي السعر النهائي لما تحجز.'),
                style: ZType.ui(size: 13, color: ZColors.muted),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                autofocus: widget.custom && widget.existing == null,
                decoration: InputDecoration(
                  labelText: context.tr('Service name', 'اسم الخدمة'),
                  hintText: widget.custom
                      ? (widget.template.category == ServiceCategory.makeup
                          ? context.tr('e.g. Henna, Airbrush makeup', 'مثلاً: حنة، ميكب إيربراش')
                          : context.tr('e.g. Braids, Extensions', 'مثلاً: ضفاير، إكستنشن'))
                      : null,
                ),
                validator: (value) => Validators.isValidName(value)
                    ? null
                    : context.trRead('Enter a service name.', 'اكتبي اسم الخدمة.'),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _minPrice,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: context.tr('From', 'من'),
                        suffixText: 'EGP',
                      ),
                      validator: _validatePrice,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _maxPrice,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: context.tr('To', 'إلى'),
                        suffixText: 'EGP',
                      ),
                      validator: (value) {
                        final error = _validatePrice(value);
                        if (error != null) return error;
                        final min = double.tryParse(_minPrice.text.trim());
                        final max = double.parse(value!.trim());
                        return min != null && max < min
                            ? context.trRead('Must be ≥ "From".', 'لازم يكون أكبر من "من".')
                            : null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _duration,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.tr('How long it takes', 'بتاخد قد إيه'),
                  suffixText: context.tr('minutes', 'دقيقة'),
                  prefixIcon: const Icon(Icons.schedule_rounded),
                ),
                validator: (value) {
                  final minutes = int.tryParse(value?.trim() ?? '');
                  return minutes == null || minutes <= 0
                      ? context.trRead('Enter a valid duration.', 'اكتبي مدة صحيحة.')
                      : null;
                },
              ),
              const SizedBox(height: 20),
              GahzaPrimaryButton(
                label: context.tr('Save service', 'احفظي الخدمة'),
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
