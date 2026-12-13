// lib/features/client/booking_form_screen.dart
//
// /client/book/:artistId – workflow step 1: the client creates an occasion
// and sends the request. Multi-step, validated form (requirement A):
//   1. Occasion – type, date (only the artist's free days), location (GPS +
//      reverse geocoding REST API, or typed)
//   2. People – a group booking: each person with her services and time
//   3. Look – reference photo (camera / gallery) tagged by Gemini, notes
//   4. Review – price estimate, travel fee, deposit; send
// Every change is saved as a Hive draft (requirement I), so a half-filled
// form survives closing the app.
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/pricing.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/booking.dart';
import '../../providers/discover_provider.dart';
import '../../providers/session_provider.dart';
import '../../services/ai_service.dart';
import '../../services/artist_repo.dart';
import '../../services/booking_repo.dart';
import '../../services/local_store.dart';
import '../../services/location_service.dart';
import '../../services/route_service.dart';
import '../common/booking_widgets.dart';
import '../common/photo_picker.dart';
import 'artist_card.dart';

class BookingFormScreen extends StatelessWidget {
  const BookingFormScreen({super.key, required this.artistId});
  final String artistId;

  @override
  Widget build(BuildContext context) {
    return StreamProvider<Live<ArtistProfile>>(
      create: (_) => ArtistRepo.watchProfile(artistId).live(),
      initialData: const Live.loading(),
      catchError: (_, e) => Live.error(e!),
      child: Builder(builder: (context) {
        final live = context.watch<Live<ArtistProfile>>();
        if (!live.hasData) {
          return Scaffold(
            appBar: AppBar(title: Text(context.tr('Book', 'احجزي'))),
            body: live.when(data: (_) => const SizedBox()),
          );
        }
        return _BookingForm(artist: live.data!);
      }),
    );
  }
}

class _BookingForm extends StatefulWidget {
  const _BookingForm({required this.artist});
  final ArtistProfile artist;

  @override
  State<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<_BookingForm> {
  ArtistProfile get artist => widget.artist;
  String get _draftKey => 'book_${artist.uid}';

  int _step = 0;
  String? _occasion;
  DateTime? _day;
  final _address = TextEditingController();
  double? _lat;
  double? _lng;
  List<OccasionPerson> _people = [];
  final _notes = TextEditingController();
  XFile? _photo;
  List<String> _tags = [];
  String _lookDescription = '';

  bool _locating = false;
  bool _analyzing = false;
  bool _sending = false;
  bool _showErrors = false;

  @override
  void initState() {
    super.initState();
    _restore();
    _address.addListener(_saveDraft);
    _notes.addListener(_saveDraft);
  }

  @override
  void dispose() {
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ Hive draft
  void _restore() {
    final d = LocalStore.drafts.get(_draftKey) as Map<dynamic, dynamic>?;
    if (d != null) {
      _step = (d['step'] as int? ?? 0).clamp(0, 3);
      _occasion = d['occasion'] as String?;
      final day = DateTime.tryParse(d['day'] as String? ?? '');
      _day = day != null && !day.isBefore(_today) && artist.isAvailableOn(day) ? day : null;
      _address.text = d['address'] as String? ?? '';
      _lat = (d['lat'] as num?)?.toDouble();
      _lng = (d['lng'] as num?)?.toDouble();
      _people = [
        for (final p in (d['people'] as List? ?? const []))
          OccasionPerson.fromMap(Map<String, dynamic>.from(p as Map)),
      ];
      _notes.text = d['notes'] as String? ?? '';
      final path = d['photo'] as String?;
      // blob: URLs on the web don't survive a reload, so the photo isn't restored there
      if (path != null && !kIsWeb && File(path).existsSync()) _photo = XFile(path);
      _tags = List<String>.from(d['tags'] as List? ?? const []);
      _lookDescription = d['lookDescription'] as String? ?? '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.trRead('We restored your draft', 'رجّعنالك المسودة')),
          action: SnackBarAction(
            label: context.trRead('Start over', 'من الأول'),
            onPressed: _startOver,
          ),
        ));
      });
    } else {
      // first time: bring the look from the AI matcher, add the client
      final look = context.read<DiscoverProvider>();
      if (look.lookPhoto != null && look.lookTags.isNotEmpty) {
        _photo = look.lookPhoto;
        _tags = look.lookTags;
        _lookDescription = look.look?.description ?? '';
      }
      final me = context.read<SessionProvider>().user?.name.split(' ').first ?? '';
      if (me.isNotEmpty) {
        _people = [OccasionPerson(name: me, roleId: 'me', serviceIds: const [], time: '')];
      }
    }
  }

  void _saveDraft() {
    LocalStore.drafts.put(_draftKey, {
      'step': _step,
      'occasion': _occasion,
      'day': _day?.toIso8601String(),
      'address': _address.text,
      'lat': _lat,
      'lng': _lng,
      'people': _people.map((p) => p.toMap()).toList(),
      'notes': _notes.text,
      'photo': _photo?.path,
      'tags': _tags,
      'lookDescription': _lookDescription,
      'savedAt': DateTime.now().toIso8601String(),
    });
  }

  void _update(VoidCallback f) {
    setState(f);
    _saveDraft();
  }

  void _startOver() {
    LocalStore.drafts.delete(_draftKey);
    setState(() {
      _step = 0;
      _occasion = null;
      _day = null;
      _address.clear();
      _lat = _lng = null;
      _people = [];
      _notes.clear();
      _photo = null;
      _tags = [];
      _lookDescription = '';
      _showErrors = false;
    });
  }

  // ------------------------------------------------------------ validation
  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  List<String> _errorsFor(int step) {
    final e = <String>[];
    switch (step) {
      case 0:
        if (_occasion == null) e.add(context.trRead('Pick the occasion', 'اختاري المناسبة'));
        if (_day == null) e.add(context.trRead('Pick the date', 'اختاري التاريخ'));
        if (_address.text.trim().length < 5) {
          e.add(context.trRead('Add the address (or use GPS)', 'اكتبي العنوان (أو استخدمي GPS)'));
        }
      case 1:
        if (_people.isEmpty) e.add(context.trRead('Add at least one person', 'ضيفي شخص واحد على الأقل'));
        for (final p in _people) {
          if (p.serviceIds.isEmpty) {
            e.add(context.trRead('Pick services for ${p.name}', 'اختاري خدمات لـ ${p.name}'));
          }
          if (p.time.isEmpty) e.add(context.trRead('Pick a time for ${p.name}', 'اختاري ميعاد لـ ${p.name}'));
        }
    }
    return e;
  }

  void _next() {
    if (_errorsFor(_step).isNotEmpty) {
      setState(() => _showErrors = true);
      return;
    }
    _update(() {
      _showErrors = false;
      _step = (_step + 1).clamp(0, 3);
    });
  }

  // --------------------------------------------------------------- actions
  Future<void> _pickDay() async {
    var first = _today.add(const Duration(days: 1));
    var tries = 0;
    while (!artist.isAvailableOn(first) && tries++ < 365) {
      first = first.add(const Duration(days: 1));
    }
    final initial = _day != null && artist.isAvailableOn(_day!) ? _day! : first;
    final d = await showDatePicker(
      context: context,
      firstDate: _today,
      lastDate: _today.add(const Duration(days: 365)),
      initialDate: initial,
      selectableDayPredicate: artist.isAvailableOn,
      helpText: context.tr('Days the artist is free', 'الأيام اللي الأرتست فاضية فيها'),
    );
    if (d != null) _update(() => _day = d);
  }

  Future<void> _useGps() async {
    setState(() => _locating = true);
    try {
      final pos = await LocationService.current();
      final address = await RouteService.addressFor(pos.latitude, pos.longitude);
      _update(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        if (address != null) _address.text = address;
      });
      if (address == null && mounted) {
        showSnack(context, context.trRead('Location saved – please type the address details',
            'اتحفظ المكان – اكتبي تفاصيل العنوان'));
      }
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _editPerson([int? index]) async {
    final result = await showModalBottomSheet<OccasionPerson>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PersonSheet(
        artist: artist,
        initial: index == null ? null : _people[index],
        isWedding: _occasion == 'wedding' || _occasion == 'katb_ketab',
      ),
    );
    if (result == null) return;
    _update(() {
      if (index == null) {
        _people = [..._people, result];
      } else {
        _people = [..._people]..[index] = result;
      }
    });
  }

  Future<void> _pickLook() async {
    final file = await pickPhoto(context, maxWidth: 1200);
    if (file == null) return;
    _update(() {
      _photo = file;
      _tags = [];
      _lookDescription = '';
      _analyzing = true;
    });
    try {
      final r = await AiService.tagLook(await file.readAsBytes());
      if (!mounted) return;
      _update(() {
        _tags = r.tags;
        _lookDescription = r.description;
      });
      if (!r.isLook) {
        showSnack(context, context.trRead('This photo doesn\'t show a makeup look or hairstyle.',
            'الصورة دي مفيهاش ميكب أو تسريحة.'));
      }
    } catch (_) {
      if (mounted) {
        showSnack(context, context.trRead('AI tagging failed – the photo is still attached.',
            'التحليل فشل – الصورة لسه متضافة.'));
      }
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<void> _send() async {
    for (var s = 0; s < 2; s++) {
      if (_errorsFor(s).isNotEmpty) {
        setState(() {
          _step = s;
          _showErrors = true;
        });
        return;
      }
    }
    final user = context.read<SessionProvider>().user!;
    setState(() => _sending = true);
    try {
      final id = await BookingRepo.request(
        client: user,
        artist: artist,
        occasionType: _occasion!,
        day: _day!,
        location: GeoAddress(address: _address.text.trim(), lat: _lat, lng: _lng),
        people: _people,
        notes: _notes.text.trim(),
        styleTags: _tags,
        referencePhoto: _photo,
      );
      await LocalStore.drafts.delete(_draftKey);
      if (!mounted) return;
      showSnack(context, context.trRead('Request sent to ${artist.displayName} 💌',
          'الطلب اتبعت لـ ${artist.displayName} 💌'));
      context.pushReplacement('/booking/$id');
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ------------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    final errors = _showErrors ? _errorsFor(_step) : const <String>[];
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _update(() => _step--);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('Book ${artist.displayName}', 'احجزي ${artist.displayName}')),
          actions: [
            IconButton(
              tooltip: context.tr('Start over', 'من الأول'),
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _sending ? null : _startOver,
            ),
          ],
        ),
        body: Column(
          children: [
            _StepHeader(step: _step, onTap: (i) {
              if (i < _step) _update(() => _step = i);
            }),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0.05, 0), end: Offset.zero).animate(a),
                    child: c,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(_step),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      ...switch (_step) {
                        0 => _occasionStep(),
                        1 => _peopleStep(),
                        2 => _lookStep(),
                        _ => _reviewStep(),
                      },
                      if (errors.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        for (final e in errors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(children: [
                              Icon(Icons.error_outline, size: 18, color: Theme.of(context).colorScheme.error),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(e, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                              ),
                            ]),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                if (_step > 0)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: OutlinedButton(
                      onPressed: _sending ? null : () => _update(() => _step--),
                      child: Text(context.tr('Back', 'رجوع')),
                    ),
                  ),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _sending || _analyzing ? null : (_step == 3 ? _send : _next),
                    icon: _sending
                        ? const SizedBox(
                            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(_step == 3 ? Icons.send : Icons.arrow_forward),
                    label: Text(_step == 3
                        ? (_sending
                            ? context.tr('Sending…', 'بنبعت…')
                            : context.tr('Send request', 'ابعتي الطلب'))
                        : _step == 2 && _photo == null
                            ? context.tr('Skip', 'تخطي')
                            : context.tr('Next', 'التالي')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _occasionStep() {
    final ar = context.isAr;
    final occasions = OccasionType.all.where((o) => artist.occasions.contains(o.id)).toList();
    return [
      SectionTitle(context.tr('What\'s the occasion?', 'المناسبة إيه؟')),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in occasions.isEmpty ? OccasionType.all : occasions)
          ChoiceChip(
            label: Text('${o.emoji} ${o.label(ar)}'),
            selected: _occasion == o.id,
            onSelected: (_) => _update(() => _occasion = o.id),
          ),
      ]),
      SectionTitle(context.tr('When?', 'إمتى؟')),
      Card(
        child: ListTile(
          leading: const Icon(Icons.event),
          title: Text(_day == null ? context.tr('Pick a date', 'اختاري التاريخ') : fmtDay(context, _day!)),
          subtitle: Text(context.tr('Only days the artist is free can be picked',
              'تقدري تختاري الأيام اللي الأرتست فاضية فيها بس')),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickDay,
        ),
      ),
      SectionTitle(context.tr('Where?', 'فين؟')),
      TextField(
        controller: _address,
        maxLines: 2,
        decoration: InputDecoration(
          labelText: context.tr('Home or venue address', 'عنوان البيت أو القاعة'),
          prefixIcon: const Icon(Icons.place_outlined),
        ),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: _locating ? null : _useGps,
          icon: _locating
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.my_location),
          label: Text(_lat == null
              ? context.tr('Use my current location', 'استخدمي مكاني الحالي')
              : context.tr('Location pinned ✓ (update)', 'المكان متحدد ✓ (تحديث)')),
        ),
      ),
    ];
  }

  List<Widget> _peopleStep() {
    final ar = context.isAr;
    final estimate = Pricing.estimate(artist, _people);
    return [
      SectionTitle(
        context.tr('Who\'s getting ready?', 'مين هتجهز؟'),
        trailing: TextButton.icon(
          onPressed: () => _editPerson(),
          icon: const Icon(Icons.person_add_alt),
          label: Text(context.tr('Add', 'إضافة')),
        ),
      ),
      Text(
        context.tr('One booking can cover the whole group – bride, mother, sisters, friends.',
            'حجز واحد يكفي المجموعة كلها – العروسة، الأم، الأخوات، الصحاب.'),
        style: TextStyle(color: Theme.of(context).hintColor),
      ),
      const SizedBox(height: 12),
      if (_people.isEmpty)
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_add_alt),
            title: Text(context.tr('Add the first person', 'ضيفي أول شخص')),
            onTap: () => _editPerson(),
          ),
        ),
      for (var i = 0; i < _people.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              onTap: () => _editPerson(i),
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text('${_people[i].name} · ${PersonRole.byId(_people[i].roleId).label(ar)}'),
              subtitle: Text(
                [
                  if (_people[i].time.isNotEmpty) '🕒 ${_people[i].time}',
                  ..._people[i].serviceIds.map((id) => ServiceTemplate.byId(id)?.label(ar) ?? id),
                ].join(' · ').ifEmpty(context.tr('Tap to pick services and time', 'دوسي واختاري الخدمات والميعاد')),
              ),
              trailing: IconButton(
                tooltip: context.tr('Remove', 'حذف'),
                icon: const Icon(Icons.close),
                onPressed: () => _update(() => _people = [..._people]..removeAt(i)),
              ),
            ),
          ),
        ),
      if (!estimate.isEmpty)
        Card(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
          child: ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: Text(estimate.format(), style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(context.tr(
                'Estimate from ${artist.displayName}\'s prices · ${Pricing.minutes(artist, _people)} min of work',
                'تقدير من أسعار ${artist.displayName} · ${Pricing.minutes(artist, _people)} دقيقة شغل')),
          ),
        ),
    ];
  }

  List<Widget> _lookStep() {
    final t = Theme.of(context);
    return [
      SectionTitle(context.tr('Your dream look (optional)', 'اللوك اللي في بالك (اختياري)')),
      Text(
        context.tr('Add a reference photo – AI tags the style and writes a clear brief for the artist.',
            'ضيفي صورة – الذكاء الاصطناعي هيحدد الستايل ويكتب ملخص واضح للأرتست.'),
        style: TextStyle(color: t.hintColor),
      ),
      const SizedBox(height: 12),
      if (_photo == null)
        OutlinedButton.icon(
          onPressed: _pickLook,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(context.tr('Add reference photo', 'ضيفي صورة')),
        )
      else
        Card(
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PickedImage(_photo!.path, width: 110, height: 140),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_analyzing) ...[
                        Text(context.tr('AI is reading the look…', 'بنحلل اللوك…'),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(),
                      ] else ...[
                        if (_lookDescription.isNotEmpty)
                          Text(_lookDescription, style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final tag in _tags) TagPill(tag, highlight: true),
                        ]),
                      ],
                      const SizedBox(height: 4),
                      Row(children: [
                        TextButton(
                          onPressed: _analyzing ? null : _pickLook,
                          child: Text(context.tr('Change', 'غيّري')),
                        ),
                        TextButton(
                          onPressed: _analyzing
                              ? null
                              : () => _update(() {
                                    _photo = null;
                                    _tags = [];
                                    _lookDescription = '';
                                  }),
                          child: Text(context.tr('Remove', 'شيلي')),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      SectionTitle(context.tr('Notes for the artist', 'ملاحظات للأرتست')),
      TextField(
        controller: _notes,
        maxLines: 4,
        maxLength: 500,
        decoration: InputDecoration(
          hintText: context.tr('Hair length, skin type, allergies, veil, dress colour…',
              'طول الشعر، نوع البشرة، حساسية، طرحة، لون الفستان…'),
          alignLabelWithHint: true,
        ),
      ),
    ];
  }

  List<Widget> _reviewStep() {
    final ar = context.isAr;
    final t = Theme.of(context);
    final estimate = Pricing.estimate(artist, _people);
    final occ = OccasionType.byId(_occasion);
    final deposit = Pricing.deposit(estimate.mid + artist.travelFee);
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text(occ.emoji, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(occ.label(ar), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                      if (_day != null) Text(fmtDay(context, _day!), style: TextStyle(color: t.hintColor)),
                    ],
                  ),
                ),
              ]),
              const Divider(height: 24),
              _Line(Icons.place_outlined, _address.text),
              _Line(Icons.groups_2_outlined,
                  '${_people.length} ${context.tr('people', 'أشخاص')} · ${_people.fold<int>(0, (n, p) => n + p.serviceIds.length)} ${context.tr('services', 'خدمات')}'),
              for (final p in _people)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 30, bottom: 4),
                  child: Text(
                    '${p.time} – ${p.name}: ${p.serviceIds.map((id) => ServiceTemplate.byId(id)?.label(ar) ?? id).join(', ')}',
                    style: TextStyle(color: t.hintColor),
                  ),
                ),
              if (_tags.isNotEmpty) _Line(Icons.auto_awesome, _tags.join(', ')),
              if (_notes.text.trim().isNotEmpty) _Line(Icons.notes, _notes.text.trim()),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('Price', 'السعر'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _Row(context.tr('Services estimate', 'تقدير الخدمات'), estimate.format()),
              _Row(context.tr('Travel fee', 'المواصلات'),
                  _lat == null || artist.lat == null
                      ? egp(artist.travelFee)
                      : context.tr('from ${egp(artist.travelFee)} (by distance)', 'من ${egp(artist.travelFee)} (حسب المسافة)')),
              const SizedBox(height: 8),
              Text(
                context.tr(
                    'The artist replies with a final price. You can accept or counter-offer. '
                        'To confirm you pay a ${(AppConst.depositRate * 100).round()}% deposit (about ${egp(deposit)}) – '
                        'released to the artist only after she checks in with your QR code.',
                    'الأرتست هترد بسعر نهائي. تقدري توافقي أو تقترحي سعر تاني. '
                        'للتأكيد هتدفعي عربون ${(AppConst.depositRate * 100).round()}% (حوالي ${egp(deposit)}) – '
                        'بيوصل للأرتست بعد ما تعمل check-in بالـ QR بتاعك.'),
                style: TextStyle(color: t.hintColor, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
      if (_photo != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            context.tr('✨ AI will write a brief for the artist from your request and photo.',
                '✨ الذكاء الاصطناعي هيكتب ملخص للأرتست من طلبك وصورتك.'),
            style: TextStyle(color: t.colorScheme.primary),
          ),
        ),
    ];
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: Theme.of(context).hintColor),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.onTap});
  final int step;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final labels = [
      context.tr('Occasion', 'المناسبة'),
      context.tr('People', 'الأشخاص'),
      context.tr('Look', 'اللوك'),
      context.tr('Send', 'إرسال'),
    ];
    final p = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onTap(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                  child: Column(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 5,
                      decoration: BoxDecoration(
                        color: i <= step ? p : p.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(labels[i],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: i == step ? FontWeight.w800 : FontWeight.w500,
                          color: i <= step ? p : Theme.of(context).hintColor,
                        )),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Add / edit one person: name, who she is, services, time.
class _PersonSheet extends StatefulWidget {
  const _PersonSheet({required this.artist, this.initial, required this.isWedding});
  final ArtistProfile artist;
  final OccasionPerson? initial;
  final bool isWedding;

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late String _role = widget.initial?.roleId ?? (widget.isWedding ? 'bride' : 'me');
  late final Set<String> _services = {...?widget.initial?.serviceIds};
  late String _time = widget.initial?.time ?? '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final parts = _time.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: parts.length == 2
          ? TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]))
          : const TimeOfDay(hour: 12, minute: 0),
    );
    if (t != null) {
      setState(() => _time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.isAr;
    final err = Theme.of(context).colorScheme.error;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text(widget.initial == null ? context.tr('Add a person', 'ضيفي شخص') : context.tr('Edit', 'تعديل'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: context.tr('Name', 'الاسم')),
                validator: (v) => (v ?? '').trim().length < 2
                    ? context.trRead('Enter a name', 'اكتبي الاسم')
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: InputDecoration(labelText: context.tr('Who is she?', 'هي مين؟')),
                items: [
                  for (final r in PersonRole.all) DropdownMenuItem(value: r.id, child: Text(r.label(ar))),
                ],
                onChanged: (v) => setState(() => _role = v ?? _role),
              ),
              const SizedBox(height: 12),
              Text(context.tr('Services', 'الخدمات'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              FormField<Set<String>>(
                validator: (_) => _services.isEmpty
                    ? context.trRead('Pick at least one service', 'اختاري خدمة واحدة على الأقل')
                    : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final s in widget.artist.services)
                        FilterChip(
                          label: Text('${ServiceTemplate.byId(s.id)?.label(ar) ?? s.name} · '
                              '${s.priceMin.toStringAsFixed(0)}'),
                          selected: _services.contains(s.id),
                          onSelected: (on) {
                            setState(() => on ? _services.add(s.id) : _services.remove(s.id));
                            field.didChange(_services);
                          },
                        ),
                    ]),
                    if (field.hasError)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(field.errorText!, style: TextStyle(color: err, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FormField<String>(
                validator: (_) => _time.isEmpty ? context.trRead('Pick a time', 'اختاري الميعاد') : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _pickTime();
                        field.didChange(_time);
                      },
                      icon: const Icon(Icons.schedule),
                      label: Text(_time.isEmpty
                          ? context.tr('Ready by what time?', 'تبقى جاهزة الساعة كام؟')
                          : '${context.tr('Starts at', 'تبدأ الساعة')} $_time'),
                    ),
                    if (field.hasError)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(field.errorText!, style: TextStyle(color: err, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  Navigator.pop(
                    context,
                    OccasionPerson(
                      name: _name.text.trim(),
                      roleId: _role,
                      serviceIds: _services.toList(),
                      time: _time,
                    ),
                  );
                },
                child: Text(context.tr('Save', 'حفظ')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
