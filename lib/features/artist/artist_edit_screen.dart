// lib/features/artist/artist_edit_screen.dart
//
// The artist's public profile: bio, services & prices, occasions, areas,
// travel fee and base location (GPS). Requirement A (validated form) and
// G (GPS).
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../services/artist_repo.dart';
import '../../services/location_service.dart';

class ArtistEditScreen extends StatelessWidget {
  const ArtistEditScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<ArtistProfile>>();
    if (!live.hasData) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('Artist profile', 'بروفايل الأرتست'))),
        body: live.when(data: (_) => const SizedBox()),
      );
    }
    // The form keeps its own copy; it is created once from the live value.
    return _ArtistForm(initial: live.data!);
  }
}

class _ArtistForm extends StatefulWidget {
  const _ArtistForm({required this.initial});
  final ArtistProfile initial;

  @override
  State<_ArtistForm> createState() => _ArtistFormState();
}

class _ArtistFormState extends State<_ArtistForm> {
  final _form = GlobalKey<FormState>();
  late final _bio = TextEditingController(text: widget.initial.bio);
  late final _instagram = TextEditingController(text: widget.initial.instagram ?? '');
  late final _travelFee = TextEditingController(
      text: widget.initial.travelFee == 0 ? '' : widget.initial.travelFee.toStringAsFixed(0));
  late Set<String> _occasions = {...widget.initial.occasions};
  late Set<String> _areas = {...widget.initial.areas};
  late List<ArtistService> _services = [...widget.initial.services];
  late double? _lat = widget.initial.lat;
  late double? _lng = widget.initial.lng;
  bool _locating = false;
  bool _saving = false;

  @override
  void dispose() {
    _bio.dispose();
    _instagram.dispose();
    _travelFee.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      final pos = await LocationService.current();
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _editService([int? index]) async {
    final result = await showModalBottomSheet<ArtistService>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ServiceSheet(
        initial: index == null ? null : _services[index],
        taken: {for (final s in _services) s.id} ..remove(index == null ? null : _services[index].id),
      ),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _services = [..._services, result];
      } else {
        _services = [..._services]..[index] = result;
      }
    });
  }

  Future<void> _save() async {
    final ok = _form.currentState!.validate();
    if (!ok) {
      showSnack(context, context.trRead('Check the highlighted fields', 'راجعي الخانات المعلّمة'),
          error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final ig = _instagram.text.trim().replaceFirst('@', '');
      await ArtistRepo.saveProfile(widget.initial.copyWith(
        bio: _bio.text.trim(),
        instagram: ig,
        travelFee: double.tryParse(_travelFee.text.trim()) ?? 0,
        occasions: _occasions.toList(),
        areas: _areas.toList(),
        services: _services,
        lat: _lat,
        lng: _lng,
      ));
      if (!mounted) return;
      showSnack(context, context.trRead('Profile saved', 'اتحفظ البروفايل'));
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isAr;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Artist profile', 'بروفايل الأرتست'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            // ---------------------------------------------------- about
            SectionTitle(context.tr('About you', 'عنك')),
            TextFormField(
              controller: _bio,
              maxLines: 4,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: context.tr('Bio', 'نبذة'),
                hintText: context.tr('Your experience, style, what clients love about you',
                    'خبرتك، ستايلك، العميلات بيحبوا فيكي إيه'),
                alignLabelWithHint: true,
              ),
              validator: (v) => (v == null || v.trim().length < 20)
                  ? context.trRead('Write at least 20 characters', 'اكتبي ٢٠ حرف على الأقل')
                  : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _instagram,
              decoration: const InputDecoration(
                labelText: 'Instagram',
                prefixText: '@',
              ),
              validator: (v) {
                final s = (v ?? '').trim().replaceFirst('@', '');
                if (s.isEmpty) return null;
                return RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(s)
                    ? null
                    : context.trRead('Letters, numbers, . and _ only', 'حروف وأرقام و . و _ بس');
              },
            ),

            // ------------------------------------------------- services
            SectionTitle(
              context.tr('Services & prices', 'الخدمات والأسعار'),
              trailing: TextButton.icon(
                onPressed: () => _editService(),
                icon: const Icon(Icons.add),
                label: Text(context.tr('Add', 'إضافة')),
              ),
            ),
            FormField<List<ArtistService>>(
              initialValue: _services,
              validator: (_) => _services.isEmpty
                  ? context.trRead('Add at least one service', 'ضيفي خدمة واحدة على الأقل')
                  : null,
              builder: (field) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_services.isEmpty)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.brush_outlined),
                        title: Text(context.tr('No services yet', 'مفيش خدمات لسه')),
                        subtitle: Text(context.tr('Clients book you by service',
                            'العميلات بيحجزوا على حسب الخدمة')),
                        onTap: () => _editService(),
                      ),
                    ),
                  for (var i = 0; i < _services.length; i++)
                    Card(
                      child: ListTile(
                        leading: Icon(_services[i].category == ServiceCategory.makeup
                            ? Icons.brush_outlined
                            : Icons.content_cut),
                        title: Text(_serviceLabel(_services[i], ar)),
                        subtitle: Text(
                            '${_price(_services[i])} EGP · ${_services[i].minutes} ${context.tr('min', 'دقيقة')}'),
                        onTap: () => _editService(i),
                        trailing: IconButton(
                          tooltip: context.tr('Remove', 'حذف'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() => _services = [..._services]..removeAt(i)),
                        ),
                      ),
                    ),
                  if (field.hasError)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 4),
                      child: Text(field.errorText!,
                          style: TextStyle(color: t.colorScheme.error, fontSize: 12)),
                    ),
                ],
              ),
            ),

            // ------------------------------------------------ occasions
            SectionTitle(context.tr('Occasions you take', 'المناسبات اللي بتشتغلي فيها')),
            _ChipsField(
              options: {for (final o in OccasionType.all) o.id: '${o.emoji} ${o.label(ar)}'},
              selected: _occasions,
              onChanged: (s) => setState(() => _occasions = s),
              emptyError: context.tr('Pick at least one occasion', 'اختاري مناسبة واحدة على الأقل'),
            ),

            // ---------------------------------------------------- areas
            SectionTitle(context.tr('Areas you travel to', 'المناطق اللي بتروحيها')),
            _ChipsField(
              options: {for (final a in Areas.all) a: a},
              selected: _areas,
              onChanged: (s) => setState(() => _areas = s),
              emptyError: context.tr('Pick at least one area', 'اختاري منطقة واحدة على الأقل'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _travelFee,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.tr('Base travel fee', 'مصاريف المواصلات'),
                suffixText: 'EGP',
                helperText: context.tr('Added to every home / venue visit',
                    'بتتضاف على كل زيارة للبيت أو القاعة'),
              ),
              validator: (v) {
                final s = (v ?? '').trim();
                if (s.isEmpty) return null;
                final n = double.tryParse(s);
                return n == null || n < 0 || n > 5000
                    ? context.trRead('Enter 0–5000', 'اكتبي رقم من ٠ لـ ٥٠٠٠')
                    : null;
              },
            ),

            // ------------------------------------------------- location
            SectionTitle(context.tr('Where you start from', 'بتتحركي منين')),
            Card(
              child: ListTile(
                leading: const Icon(Icons.my_location),
                title: Text(_lat == null
                    ? context.tr('Not set', 'مش متحدد')
                    : '${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)}'),
                subtitle: Text(context.tr(
                    'Used to show you to nearby clients and estimate travel time',
                    'بنستخدمه نوريكي للعميلات القريبين ونحسب وقت المشوار')),
                trailing: _locating
                    ? const SizedBox(
                        width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : TextButton(
                        onPressed: _useMyLocation,
                        child: Text(context.tr('Use GPS', 'استخدمي GPS')),
                      ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check),
            label: Text(context.tr('Save profile', 'حفظ البروفايل')),
          ),
        ),
      ),
    );
  }
}

String _serviceLabel(ArtistService s, bool ar) =>
    ServiceTemplate.byId(s.id)?.label(ar) ?? s.name;

String _price(ArtistService s) => s.priceMin == s.priceMax
    ? s.priceMin.toStringAsFixed(0)
    : '${s.priceMin.toStringAsFixed(0)}–${s.priceMax.toStringAsFixed(0)}';

/// Multi-select chips with a "pick at least one" validation message.
class _ChipsField extends StatelessWidget {
  const _ChipsField({
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.emptyError,
  });

  final Map<String, String> options;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final String emptyError;

  @override
  Widget build(BuildContext context) {
    return FormField<Set<String>>(
      validator: (_) => selected.isEmpty ? emptyError : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final e in options.entries)
                FilterChip(
                  label: Text(e.value),
                  selected: selected.contains(e.key),
                  onSelected: (on) {
                    final next = {...selected};
                    on ? next.add(e.key) : next.remove(e.key);
                    onChanged(next);
                    field.didChange(next);
                  },
                ),
            ],
          ),
          if (field.hasError)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 4),
              child: Text(field.errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet to add or edit one service.
class _ServiceSheet extends StatefulWidget {
  const _ServiceSheet({this.initial, required this.taken});
  final ArtistService? initial;

  /// Service ids already on the menu (can't be added twice).
  final Set<String?> taken;

  @override
  State<_ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<_ServiceSheet> {
  final _form = GlobalKey<FormState>();
  late String? _templateId = widget.initial?.id;
  late final _min = TextEditingController(text: widget.initial?.priceMin.toStringAsFixed(0) ?? '');
  late final _max = TextEditingController(text: widget.initial?.priceMax.toStringAsFixed(0) ?? '');
  late final _minutes = TextEditingController(text: widget.initial?.minutes.toString() ?? '');

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    _minutes.dispose();
    super.dispose();
  }

  void _pickTemplate(String? id) {
    setState(() => _templateId = id);
    final tpl = id == null ? null : ServiceTemplate.byId(id);
    if (tpl != null && _minutes.text.isEmpty) _minutes.text = tpl.minutes.toString();
  }

  void _done() {
    if (!_form.currentState!.validate()) return;
    final tpl = ServiceTemplate.byId(_templateId!)!;
    final min = double.parse(_min.text.trim());
    final max = _max.text.trim().isEmpty ? min : double.parse(_max.text.trim());
    Navigator.pop(
      context,
      ArtistService(
        id: tpl.id,
        name: tpl.en,
        category: tpl.category,
        priceMin: min,
        priceMax: max,
        minutes: int.parse(_minutes.text.trim()),
      ),
    );
  }

  String? _money(String? v, {bool optional = false}) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return optional ? null : context.trRead('Required', 'مطلوب');
    final n = double.tryParse(s);
    if (n == null || n <= 0 || n > 100000) return context.trRead('Enter a price', 'اكتبي سعر');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isAr;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.initial == null
                  ? context.tr('Add service', 'إضافة خدمة')
                  : context.tr('Edit service', 'تعديل الخدمة'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _templateId,
              decoration: InputDecoration(labelText: context.tr('Service', 'الخدمة')),
              items: [
                for (final s in ServiceTemplate.all)
                  if (!widget.taken.contains(s.id))
                    DropdownMenuItem(value: s.id, child: Text(s.label(ar))),
              ],
              onChanged: _pickTemplate,
              validator: (v) => v == null ? context.trRead('Pick a service', 'اختاري خدمة') : null,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _min,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        labelText: context.tr('Price from', 'السعر من'), suffixText: 'EGP'),
                    validator: (v) => _money(v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _max,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        labelText: context.tr('Price to', 'لحد'), suffixText: 'EGP'),
                    validator: (v) {
                      final e = _money(v, optional: true);
                      if (e != null) return e;
                      final min = double.tryParse(_min.text.trim());
                      final max = double.tryParse((v ?? '').trim());
                      return min != null && max != null && max < min
                          ? context.trRead('Must be ≥ from', 'لازم أكبر من أو يساوي')
                          : null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: context.tr('Time needed', 'الوقت المطلوب'),
                  suffixText: context.tr('min', 'دقيقة')),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return n == null || n < 10 || n > 480
                    ? context.trRead('10–480 minutes', 'من ١٠ لـ ٤٨٠ دقيقة')
                    : null;
              },
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _done, child: Text(context.tr('Done', 'تم'))),
          ],
        ),
      ),
    );
  }
}
