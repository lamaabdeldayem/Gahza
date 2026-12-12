// lib/features/artist/artist_onboarding_screen.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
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
  final _radius = TextEditingController(text: '20');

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
    _radius.dispose();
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

      if (!mounted) return;

      if (doc.exists) {
        final profile = ArtistProfile.fromDoc(doc);

        _businessName.text = profile.displayName;
        _bio.text = profile.bio;

        _radius.text = profile.travelRadiusKm > 0
            ? profile.travelRadiusKm.toString()
            : '20';

        _selectedAreas
          ..clear()
          ..addAll(profile.areas);

        _services
          ..clear()
          ..addEntries(
            profile.services.map((service) => MapEntry(service.id, service)),
          );

        if (profile.lat != null && profile.lng != null) {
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

  Future<void> _getLocation() async {
    if (_locating || _saving) return;

    setState(() => _locating = true);

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();

      if (!enabled) {
        throw ArgumentError('Please enable location services.');
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        throw ArgumentError('Enable location permission in app settings.');
      }

      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw ArgumentError('Location permission is required.');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      if (!mounted) return;

      setState(() {
        _location = GeoPoint(position.latitude, position.longitude);
      });

      showSnack(
        context,
        context.trRead('Base location selected.', 'تم تحديد الموقع.'),
      );
    } catch (e) {
      if (mounted) {
        showSnack(context, AuthService.messageFor(e), error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _locating = false);
      }
    }
  }

  // ==========================================
  // ADD OR EDIT SERVICE
  // ==========================================

  Future<void> _editService(ServiceTemplate template) async {
    if (_saving) return;

    final result = await showDialog<ArtistService>(
      context: context,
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

  // ==========================================
  // SAVE ARTIST PROFILE
  // ==========================================

  Future<void> _save() async {
    if (_saving || _locating || _loading) return;

    if (!_form.currentState!.validate()) return;

    if (_selectedAreas.isEmpty) {
      showSnack(context, 'Select at least one service area.', error: true);
      return;
    }

    if (_services.isEmpty) {
      showSnack(context, 'Add at least one service.', error: true);
      return;
    }

    if (_location == null) {
      showSnack(context, 'Please select your base location.', error: true);
      return;
    }

    final session = context.read<SessionProvider>();
    final uid = session.uid;

    if (uid == null || session.role != UserRole.artist) {
      return;
    }

    setState(() => _saving = true);

    try {
      final data = <String, dynamic>{
        'displayName': _businessName.text.trim(),
        'bio': _bio.text.trim(),
        'areas': _selectedAreas.toList(),
        'travelRadiusKm': double.parse(_radius.text.trim()),
        'services': _services.values.map((service) => service.toMap()).toList(),
        'location': _location,
        'baseLocation': _location,
        'onboardingCompleted': true,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final ref = Db.artists.doc(uid);

      // Preserve existing profile information.
      // Only supply default fields if no document exists.
      await Db.fs.runTransaction((transaction) async {
        final doc = await transaction.get(ref);

        if (doc.exists) {
          transaction.update(ref, data);
        } else {
          transaction.set(ref, {
            ...data,
            'photoUrl': session.user?.photoUrl,
            'occasions': OccasionType.all.map((o) => o.id).toList(),
            'styleTags': <String>[],
            'travelFee': 0,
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
  // UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Artist profile')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _loadProfile,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final requiresOnboarding = context
        .watch<SessionProvider>()
        .requiresArtistOnboarding;

    return PopScope(
      canPop: !_saving && !requiresOnboarding,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('Artist profile setup', 'إعداد حساب الأرتست')),

          automaticallyImplyLeading: !_saving && !requiresOnboarding,

          actions: [
            if (requiresOnboarding)
              IconButton(
                tooltip: context.tr('Sign out', 'تسجيل خروج'),
                icon: const Icon(Icons.logout),
                onPressed: _saving
                    ? null
                    : () async {
                        try {
                          await context.read<SessionProvider>().signOut();
                        } catch (e) {
                          if (!context.mounted) return;

                          showSnack(
                            context,
                            AuthService.messageFor(e),
                            error: true,
                          );
                        }
                      },
              ),
          ],
        ),

        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Tell clients about your business',
                style: Theme.of(context).textTheme.headlineSmall,
              ),

              const SizedBox(height: 8),

              const Text(
                'Complete your professional profile '
                'to start offering your services.',
              ),

              const SizedBox(height: 24),

              // BUSINESS INFORMATION
              const SectionTitle('Business information'),

              TextFormField(
                controller: _businessName,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Business name',
                  prefixIcon: Icon(Icons.storefront),
                ),
                validator: (value) => Validators.isValidName(value)
                    ? null
                    : 'Enter a valid business name.',
              ),

              const SizedBox(height: 16),

              TextFormField(
                controller: _bio,
                enabled: !_saving,
                minLines: 3,
                maxLines: 5,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Professional biography',
                  hintText: 'Describe your experience and style.',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter a short biography.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              // SERVICE AREAS
              const SectionTitle('Service coverage'),

              const Text('Select the areas you can travel to.'),

              const SizedBox(height: 12),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final area in Areas.all)
                    FilterChip(
                      label: Text(area),
                      selected: _selectedAreas.contains(area),
                      onSelected: _saving
                          ? null
                          : (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedAreas.add(area);
                                } else {
                                  _selectedAreas.remove(area);
                                }
                              });
                            },
                    ),
                ],
              ),

              const SizedBox(height: 16),

              TextFormField(
                controller: _radius,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Travel radius',
                  suffixText: 'km',
                  prefixIcon: Icon(Icons.route),
                ),
                validator: (value) {
                  final radius = double.tryParse(value?.trim() ?? '');

                  if (radius == null || !radius.isFinite || radius <= 0) {
                    return 'Enter a valid travel radius.';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 24),

              // SERVICES
              const SectionTitle('Services and pricing'),

              const Text(
                'Select the services you offer and '
                'set your prices and estimated duration.',
              ),

              const SizedBox(height: 12),

              for (final category in ServiceCategory.values) ...[
                Text(
                  category == ServiceCategory.makeup
                      ? 'Makeup'
                      : 'Hair styling',
                  style: Theme.of(context).textTheme.titleMedium,
                ),

                const SizedBox(height: 8),

                for (final template in ServiceTemplate.all.where(
                  (s) => s.category == category,
                ))
                  Card(
                    child: ListTile(
                      title: Text(template.en),
                      subtitle: _services.containsKey(template.id)
                          ? Text(
                              '${_services[template.id]!.priceMin}'
                              ' - '
                              '${_services[template.id]!.priceMax}'
                              ' EGP · '
                              '${_services[template.id]!.minutes}'
                              ' min',
                            )
                          : const Text('Not added'),

                      onTap: _saving ? null : () => _editService(template),

                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: _saving
                                ? null
                                : () => _editService(template),
                            icon: Icon(
                              _services.containsKey(template.id)
                                  ? Icons.edit_outlined
                                  : Icons.add_circle_outline,
                            ),
                          ),

                          if (_services.containsKey(template.id))
                            IconButton(
                              onPressed: _saving
                                  ? null
                                  : () {
                                      setState(() {
                                        _services.remove(template.id);
                                      });
                                    },
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 16),
              ],

              // BASE LOCATION
              const SectionTitle('Base location'),

              const Text(
                'Your base location helps estimate '
                'travel distance. Select your business '
                'location rather than your private home.',
              ),

              const SizedBox(height: 12),

              OutlinedButton.icon(
                onPressed: _saving || _locating ? null : _getLocation,
                icon: const Icon(Icons.my_location),
                label: Text(
                  _locating ? 'Getting location...' : 'Use current location',
                ),
              ),

              if (_locating) const LinearProgressIndicator(),

              if (_location != null)
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.check_circle_outline,
                      color: Colors.green,
                    ),
                    title: const Text('Base location selected'),
                    subtitle: Text(
                      '${_location!.latitude.toStringAsFixed(4)}, '
                      '${_location!.longitude.toStringAsFixed(4)}',
                    ),
                  ),
                ),

              const SizedBox(height: 24),

              FilledButton(
                onPressed: _saving || _locating ? null : _save,
                child: _saving
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Text('Saving profile...'),
                        ],
                      )
                    : const Text('Save artist profile'),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// SERVICE EDITOR DIALOG
// ==========================================

class _ServiceEditorDialog extends StatefulWidget {
  const _ServiceEditorDialog({required this.template, this.existing});

  final ServiceTemplate template;
  final ArtistService? existing;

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
      return 'Enter a valid price.';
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
    return AlertDialog(
      title: Text(widget.template.en),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Service name'),
                validator: (value) => Validators.isValidName(value)
                    ? null
                    : 'Enter a service name.',
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _minPrice,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Starting price',
                  suffixText: 'EGP',
                ),
                validator: _validatePrice,
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _maxPrice,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Maximum price',
                  suffixText: 'EGP',
                ),
                validator: (value) {
                  final error = _validatePrice(value);
                  if (error != null) return error;

                  final min = double.tryParse(_minPrice.text.trim());
                  final max = double.parse(value!.trim());

                  if (min != null && max < min) {
                    return 'Must be at least starting price.';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _duration,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Duration',
                  suffixText: 'minutes',
                ),
                validator: (value) {
                  final minutes = int.tryParse(value?.trim() ?? '');

                  if (minutes == null || minutes <= 0) {
                    return 'Enter a valid duration.';
                  }

                  return null;
                },
              ),
            ],
          ),
        ),
      ),

      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save service')),
      ],
    );
  }
}
