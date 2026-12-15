// lib/features/client/booking/booking_request_screen.dart
//
// /client/book/:artistId — "05 · Build your occasion" from the Gahza design.
// One booking for a whole group: occasion, date + time (the artist's blocked
// days can't be picked), home or venue, people with their services and
// times, an optional reference look, notes, and a live price estimate.
// Every change is saved as a Hive draft (requirement I); everything is
// validated before sending (requirement A); sending creates bookings/{id}
// with status "requested" and the artist gets a push (requirement J + H).
import 'package:flutter/material.dart';
import '../../common/photo_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../core/format.dart';
import '../../../core/l10n.dart';
import '../../../core/live_data.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../models/artist.dart';
import '../../../models/booking.dart';
import '../../../providers/session_provider.dart';
import '../../../repositories/artist_repository.dart';
import '../../../repositories/booking_repository.dart';
import '../../../services/address_service.dart';
import '../../../services/local_store.dart';
import '../../../services/storage_service.dart';
import '../artist_widgets.dart';
import 'booking_draft.dart';

class BookingRequestScreen extends StatefulWidget {
  const BookingRequestScreen({super.key, required this.artistId});
  final String artistId;

  @override
  State<BookingRequestScreen> createState() => _BookingRequestScreenState();
}

class _BookingRequestScreenState extends State<BookingRequestScreen> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    return StreamProvider<LiveData<ArtistProfile?>>(
      key: ValueKey('${widget.artistId}#$_attempt'),
      create: (_) => ArtistRepository.watchArtist(widget.artistId).asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, error) => LiveData.failed(error),
      child: Builder(builder: (context) {
        final live = context.watch<LiveData<ArtistProfile?>>();
        switch (live.status) {
          case LiveStatus.loading:
            return Scaffold(appBar: AppBar(), body: const SkeletonList(count: 4));
          case LiveStatus.failed:
            return Scaffold(
              appBar: AppBar(),
              body: ErrorState(
                error: live.error ?? 'Unknown error',
                onRetry: () => setState(() => _attempt++),
              ),
            );
          case LiveStatus.ready:
            final artist = live.data;
            if (artist == null) {
              return Scaffold(
                appBar: AppBar(),
                body: EmptyState(
                  icon: Icons.person_off_outlined,
                  title: context.tr('Artist not found', 'الأرتست مش موجودة'),
                ),
              );
            }
            return _BookingForm(artist: artist);
        }
      }),
    );
  }
}

// =========================================================================
// The form
// =========================================================================
class _BookingForm extends StatefulWidget {
  const _BookingForm({required this.artist});
  final ArtistProfile artist;

  @override
  State<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<_BookingForm> {
  late final SessionProvider _session = context.read<SessionProvider>();
  late final String _uid = _session.uid ?? '';
  late final String _draftKey = 'booking:$_uid:${widget.artist.uid}';

  late BookingDraft _draft;
  late final TextEditingController _notes;
  bool _restored = false;
  bool _showIssues = false;
  bool _sending = false;
  bool _uploading = false;
  String? _sentBookingId;

  ArtistProfile get _artist => widget.artist;

  @override
  void initState() {
    super.initState();
    final saved = LocalStore.drafts.get(_draftKey);
    if (saved is Map) {
      _draft = BookingDraft.fromMap(saved);
      _restored = !_draft.isEmpty;
    } else {
      _draft = _freshDraft();
    }
    _notes = TextEditingController(text: _draft.notes);
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  BookingDraft _freshDraft() {
    final occasions = _artist.occasions;
    return BookingDraft(
      occasionType: occasions.length == 1 ? occasions.first : null,
      people: [
        OccasionPerson(
          name: _session.user?.name.trim().split(RegExp(r'\s+')).first ?? '',
          roleId: 'me',
          serviceIds: const [],
          time: '',
        ),
      ],
    );
  }

  /// Applies a change and saves the draft to Hive.
  void _update(VoidCallback change) {
    setState(change);
    LocalStore.drafts.put(_draftKey, _draft.toMap());
  }

  void _startOver() {
    LocalStore.drafts.delete(_draftKey);
    setState(() {
      _draft = _freshDraft();
      _notes.text = '';
      _restored = false;
      _showIssues = false;
    });
  }

  // ------------------------------------------------------------ actions
  Future<void> _pickDateAndTime() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final first = today.add(const Duration(days: 1));
    final last = today.add(const Duration(days: 365));
    bool free(DateTime d) => _artist.isAvailableOn(d);

    var initial = _draft.date != null && !_draft.date!.isBefore(first) ? _draft.date! : first;
    for (var i = 0; i < 366 && !free(initial); i++) {
      initial = initial.add(const Duration(days: 1));
    }
    if (!free(initial)) {
      showSnack(context, context.trRead('No free days in the next year.', 'مفيش أيام فاضية السنة دي.'),
          error: true);
      return;
    }

    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      selectableDayPredicate: free,
      helpText: context.trRead('Occasion date (greyed days are booked)', 'ميعاد المناسبة (الأيام الرمادي محجوزة)'),
    );
    if (day == null || !mounted) return;

    final current = BookingDraft.parseTime(_draft.startTime);
    final time = await showTimePicker(
      context: context,
      initialTime: current == null
          ? const TimeOfDay(hour: 19, minute: 0)
          : TimeOfDay(hour: current.$1, minute: current.$2),
      helpText: context.trRead('When does the occasion start?', 'المناسبة هتبدأ إمتى؟'),
    );
    if (!mounted) return;
    _update(() {
      _draft.date = day;
      if (time != null) _draft.startTime = BookingDraft.formatTime(time.hour, time.minute);
    });
  }

  Future<void> _editPlace() async {
    final result = await showModalBottomSheet<(String, String?, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PlaceSheet(
        place: _draft.place,
        area: _draft.area,
        address: _draft.address,
        artist: _artist,
      ),
    );
    if (result == null || !mounted) return;
    _update(() {
      _draft.place = result.$1;
      _draft.area = result.$2;
      _draft.address = result.$3;
    });
  }

  Future<void> _editPerson([int? index]) async {
    final existing = index == null ? null : _draft.people[index];
    final result = await showModalBottomSheet<({OccasionPerson? person, bool delete})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PersonSheet(
        artist: _artist,
        person: existing,
        defaultTime: _draft.startTime,
        canDelete: index != null && _draft.people.length > 1,
      ),
    );
    if (result == null || !mounted) return;
    _update(() {
      if (result.delete && index != null) {
        _draft.people.removeAt(index);
      } else if (result.person != null) {
        if (index == null) {
          _draft.people.add(result.person!);
        } else {
          _draft.people[index] = result.person!;
        }
      }
    });
  }

  Future<void> _addReference() async {
    final file = await pickPhoto(context, maxWidth: 1400);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final url = await StorageService.upload(file, 'users/$_uid/references');
      _update(() => _draft.referencePhotoUrl = url);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  String _issueText(DraftIssue issue) => switch (issue) {
        DraftIssue.occasion => context.trRead('Choose the occasion.', 'اختاري المناسبة.'),
        DraftIssue.date => context.trRead('Pick the date.', 'اختاري الميعاد.'),
        DraftIssue.dayUnavailable => context.trRead(
            '${_artist.displayName} is not available that day.', '${_artist.displayName} مش فاضية اليوم ده.'),
        DraftIssue.time => context.trRead('Pick a start time.', 'اختاري ساعة البداية.'),
        DraftIssue.area => context.trRead('Pick your area.', 'اختاري منطقتك.'),
        DraftIssue.address => context.trRead('Add the address.', 'اكتبي العنوان.'),
        DraftIssue.people => context.trRead('Add at least one person.', 'ضيفي شخص واحد على الأقل.'),
        DraftIssue.services => context.trRead(
            'Choose services and a time for everyone.', 'اختاري الخدمات والميعاد لكل واحدة.'),
      };

  Future<void> _send() async {
    setState(() => _showIssues = true);
    final issues = _draft.issues(_artist);
    if (issues.isNotEmpty) {
      showSnack(context, _issueText(issues.first), error: true);
      return;
    }
    final user = _session.user;
    if (user == null) return;

    setState(() => _sending = true);
    final estimate = _draft.estimate(_artist);
    try {
      final id = await BookingRepository.createRequest(
        clientId: user.uid,
        clientName: user.name,
        clientPhotoUrl: user.photoUrl,
        artistId: _artist.uid,
        artistName: _artist.displayName,
        artistPhotoUrl: _artist.coverUrl ?? _artist.photoUrl,
        occasionType: _draft.occasionType!,
        startsAt: _draft.startsAt!,
        place: _draft.place,
        // The area leads the address, so the artist sees it first.
        address: _draft.area == null ? _draft.address : '${_draft.area} · ${_draft.address}',
        people: _draft.people,
        estimateMin: estimate.min,
        estimateMax: estimate.max,
        travelFee: _artist.travelFeeFor(_draft.area),
        notes: _draft.notes,
        referencePhotoUrl: _draft.referencePhotoUrl,
      );
      await LocalStore.drafts.delete(_draftKey);
      if (mounted) setState(() => _sentBookingId = id);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    if (_sentBookingId != null) {
      return _SentView(artistName: _artist.displayName, bookingId: _sentBookingId!);
    }

    final t = Theme.of(context);
    final issues = _showIssues ? _draft.issues(_artist).toSet() : const <DraftIssue>{};
    final arabic = context.isAr;
    final occasions = _artist.occasions.isEmpty
        ? OccasionType.all
        : OccasionType.all.where((o) => _artist.occasions.contains(o.id)).toList();

    return Scaffold(
      bottomNavigationBar: _SendBar(
        artistName: _artist.displayName,
        sending: _sending,
        onSend: _sending || _uploading ? null : _send,
      ),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                // ------------------------------------------------ header
                Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('Back', 'رجوع'),
                      onPressed: () => context.canPop() ? context.pop() : context.go('/client/discover'),
                      style: IconButton.styleFrom(
                        backgroundColor: t.colorScheme.surface,
                        fixedSize: const Size(44, 44),
                        side: BorderSide(color: t.colorScheme.outlineVariant),
                      ),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('Build your occasion', 'جهّزي مناسبتك'),
                              style: ZType.display(size: 26, color: t.colorScheme.onSurface)),
                          Text(context.tr('with ${_artist.displayName}', 'مع ${_artist.displayName}'),
                              style: ZType.ui(size: 12, color: t.hintColor)),
                        ],
                      ),
                    ),
                  ],
                ),

                if (_restored) ...[
                  const SizedBox(height: 14),
                  _DraftBanner(savedAt: _draft.savedAt, onStartOver: _startOver),
                ],

                // ------------------------------------------------ occasion
                const SizedBox(height: 18),
                _SectionTitle(context.tr('Occasion', 'المناسبة')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final o in occasions)
                      PillChoice(
                        label: o.label(arabic),
                        selected: _draft.occasionType == o.id,
                        onTap: () => _update(() => _draft.occasionType = o.id),
                      ),
                  ],
                ),
                if (issues.contains(DraftIssue.occasion)) _ErrorText(_issueText(DraftIssue.occasion)),

                // ------------------------------------------------ date / where
                const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _InfoCard(
                          icon: Icons.calendar_month_outlined,
                          label: context.tr('DATE', 'الميعاد'),
                          value: _draft.date == null
                              ? context.tr('Pick a date', 'اختاري يوم')
                              : DateFormat('EEE, d MMM').formatL(_draft.date!),
                          detail: _timeLabel(context, _draft.startTime) ??
                              context.tr('and a start time', 'وساعة البداية'),
                          error: issues.contains(DraftIssue.date) ||
                              issues.contains(DraftIssue.time) ||
                              issues.contains(DraftIssue.dayUnavailable),
                          onTap: _pickDateAndTime,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _InfoCard(
                          icon: Icons.place_outlined,
                          label: context.tr('WHERE', 'فين'),
                          value: _draft.place == 'venue'
                              ? context.tr('At the venue', 'في القاعة')
                              : context.tr('At home', 'في البيت'),
                          detail: _draft.address.trim().isEmpty
                              ? context.tr('Add the address', 'اكتبي العنوان')
                              : [_draft.area, _draft.address.trim()].whereType<String>().join(' · '),
                          error: issues.contains(DraftIssue.address) || issues.contains(DraftIssue.area),
                          onTap: _editPlace,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final i in [DraftIssue.date, DraftIssue.dayUnavailable, DraftIssue.time, DraftIssue.area, DraftIssue.address])
                  if (issues.contains(i)) _ErrorText(_issueText(i)),

                // ------------------------------------------------ people
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: _SectionTitle(context.tr("Who's getting ready?", 'مين هتجهز؟'))),
                    Text(
                      context.tr(
                        '${_draft.people.length} ${_draft.people.length == 1 ? 'person' : 'people'}',
                        '${_draft.people.length} أشخاص',
                      ),
                      style: ZType.ui(size: 12, color: t.hintColor),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < _draft.people.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _PersonRow(
                      person: _draft.people[i],
                      index: i,
                      artist: _artist,
                      error: _showIssues &&
                          (_draft.people[i].serviceIds.isEmpty || _draft.people[i].time.isEmpty),
                      onTap: () => _editPerson(i),
                    ),
                  ),
                if (_draft.people.length < 8)
                  _DashedButton(
                    icon: Icons.add,
                    label: context.tr('Add person', 'ضيفي شخص'),
                    onTap: () => _editPerson(),
                  ),
                for (final i in [DraftIssue.people, DraftIssue.services])
                  if (issues.contains(i)) _ErrorText(_issueText(i)),

                // ------------------------------------------------ reference
                const SizedBox(height: 18),
                _SectionTitle(context.tr('Reference look', 'اللوك المطلوب')),
                const SizedBox(height: 8),
                _ReferenceCard(
                  url: _draft.referencePhotoUrl,
                  uploading: _uploading,
                  onAdd: _addReference,
                  onRemove: () => _update(() => _draft.referencePhotoUrl = null),
                ),

                // ------------------------------------------------ notes
                const SizedBox(height: 18),
                _SectionTitle(context.tr('Notes for the artist', 'ملاحظات للأرتست')),
                const SizedBox(height: 8),
                TextField(
                  controller: _notes,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 400,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (v) => _update(() => _draft.notes = v),
                  decoration: InputDecoration(
                    hintText: context.tr('Allergies, hijab styling, parking, floor number…',
                        'حساسية، لفة طرحة، ركنة، الدور…'),
                  ),
                ),

                // ------------------------------------------------ estimate
                const SizedBox(height: 8),
                _EstimateCard(draft: _draft, artist: _artist),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? _timeLabel(BuildContext context, String? hhmm) {
  final t = BookingDraft.parseTime(hhmm);
  if (t == null) return null;
  return TimeOfDay(hour: t.$1, minute: t.$2).formatL(context);
}

// =========================================================================
// Pieces
// =========================================================================
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: ZType.ui(size: 15, weight: FontWeight.w700));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: ZType.ui(size: 12.5, weight: FontWeight.w600, color: ZColors.danger)),
      );
}

class _DraftBanner extends StatelessWidget {
  const _DraftBanner({required this.savedAt, required this.onStartOver});
  final DateTime? savedAt;
  final VoidCallback onStartOver;

  @override
  Widget build(BuildContext context) {
    final when = savedAt == null ? '' : ' · ${DateFormat('d MMM, h:mm a').formatL(savedAt!)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(color: ZColors.blush, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(Icons.history_rounded, size: 18, color: ZColors.rosewoodDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(context.tr('We kept your draft$when', 'رجّعنالك المسودة$when'),
                style: ZType.ui(size: 12.5, weight: FontWeight.w600, color: ZColors.blushText)),
          ),
          TextButton(onPressed: onStartOver, child: Text(context.tr('Start over', 'ابدأي من الأول'))),
        ],
      ),
    );
  }
}

/// White card with a small uppercase label (design: DATE / WHERE).
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    required this.onTap,
    this.error = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String detail;
  final VoidCallback onTap;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Material(
      color: t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: error ? ZColors.danger : t.colorScheme.outlineVariant, width: error ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 14, color: t.hintColor),
                  const SizedBox(width: 6),
                  Text(label,
                      style: ZType.ui(size: 11, weight: FontWeight.w700, color: t.hintColor)
                          .copyWith(letterSpacing: 0.8)),
                ],
              ),
              const SizedBox(height: 4),
              Text(value, style: ZType.ui(size: 14, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ZType.ui(size: 12, color: t.hintColor)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One person (design: avatar initial, name, services, time pill).
class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.person,
    required this.index,
    required this.artist,
    required this.onTap,
    this.error = false,
  });

  final OccasionPerson person;
  final int index;
  final ArtistProfile artist;
  final VoidCallback onTap;
  final bool error;

  static List<(Color, Color)> get _tones => [
    (ZColors.aubergine, ZColors.blushOnDark),
    (ZColors.champagne, Color(0xFF5A3A22)),
    (ZColors.blush, ZColors.blushText),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final tone = _tones[index % _tones.length];
    final role = PersonRole.byId(person.roleId).label(context.isAr);
    final name = person.name.trim().isEmpty ? role : person.name.trim();
    final services = [
      for (final id in person.serviceIds)
        for (final s in artist.services)
          if (s.id == id) s.name,
    ];
    final time = _timeLabel(context, person.time);

    return Material(
      color: t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: error ? ZColors.danger : t.colorScheme.outlineVariant, width: error ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tone.$1, shape: BoxShape.circle),
                child: Text(initialsOf(name).substring(0, 1), style: ZType.display(size: 19, color: tone.$2)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(person.roleId == 'me' ? '$name · ${context.tr('me', 'أنا')}' : name,
                        style: ZType.ui(size: 14, weight: FontWeight.w700)),
                    Text(
                      services.isEmpty ? context.tr('Tap to choose services', 'دوسي واختاري الخدمات') : services.join(' + '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ZType.ui(
                        size: 12,
                        color: services.isEmpty ? ZColors.rosewood : t.hintColor,
                        weight: services.isEmpty ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: ZColors.blush, borderRadius: BorderRadius.circular(10)),
                child: Text(time ?? '—', style: ZType.ui(size: 12, weight: FontWeight.w700, color: ZColors.blushText)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dashed outline button (design: "+ Add person").
class _DashedButton extends StatelessWidget {
  const _DashedButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(color: ZColors.lineStrong, radius: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: ZColors.rosewoodDark),
                const SizedBox(width: 6),
                Text(label, style: ZType.ui(size: 13, weight: FontWeight.w700, color: ZColors.rosewoodDark)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(0.75),
        Radius.circular(radius),
      ));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
        distance += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) => old.color != color || old.radius != radius;
}

class _ReferenceCard extends StatelessWidget {
  const _ReferenceCard({
    required this.url,
    required this.uploading,
    required this.onAdd,
    required this.onRemove,
  });

  final String? url;
  final bool uploading;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (uploading) {
      return const Skeleton(height: 64, radius: 16);
    }
    if (url == null) {
      return _DashedButton(
        icon: Icons.add_a_photo_outlined,
        label: context.tr('Add a photo of the look you want (optional)', 'ضيفي صورة اللوك اللي عايزاه (اختياري)'),
        onTap: onAdd,
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(width: 46, height: 46, child: netImage(url!)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('Reference look attached', 'صورة اللوك اتضافت'),
                    style: ZType.ui(size: 13, weight: FontWeight.w700)),
                Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 12, color: ZColors.rosewoodDark),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(context.tr('Your artist will see this look', 'الأرتست هتشوف اللوك ده'),
                          style: ZType.ui(size: 12, weight: FontWeight.w600, color: ZColors.rosewoodDark)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: context.tr('Remove photo', 'شيلي الصورة'),
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }
}

/// Dark summary card (design: estimated services, travel fee, deposit).
class _EstimateCard extends StatelessWidget {
  const _EstimateCard({required this.draft, required this.artist});
  final BookingDraft draft;
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    final estimate = draft.estimate(artist);
    const label = Color(0xFFDCCFDD);
    Widget row(String name, String value) => Row(
          children: [
            Expanded(child: Text(name, style: ZType.ui(size: 13, color: label))),
            Text(value, style: ZType.ui(size: 13, weight: FontWeight.w600, color: Colors.white)),
          ],
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: ZColors.aubergine, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(
            context.tr('Estimated services', 'الخدمات (تقريباً)'),
            draft.serviceCount == 0 ? '—' : egpRange(estimate.min, estimate.max),
          ),
          const SizedBox(height: 6),
          row(
            context.tr('Travel fee', 'رسوم الانتقال'),
            artist.areas.isNotEmpty && !artist.areas.contains(draft.area)
                ? context.tr('Pick your area', 'اختاري منطقتك')
                : artist.travelFeeFor(draft.area) > 0
                    ? egp(artist.travelFeeFor(draft.area))
                    : context.tr('Free', 'مجاناً'),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(color: Color(0x24FFFFFF), height: 1),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(context.tr('Deposit to confirm', 'العربون للتأكيد'), style: ZType.ui(size: 13, color: label))),
              Text(localDigits('${(AppConst.depositRate * 100).round()}%'), style: ZType.display(size: 22, color: Colors.white)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('Nothing is charged until the artist accepts or sends a counter-offer.',
                'مفيش أي دفع غير لما الأرتست توافق أو تبعت عرض تاني.'),
            style: ZType.ui(size: 11.5, color: const Color(0xFFCDBFCB)).copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _SendBar extends StatelessWidget {
  const _SendBar({required this.artistName, required this.sending, required this.onSend});
  final String artistName;
  final bool sending;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        border: Border(top: BorderSide(color: t.colorScheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: FilledButton(
            onPressed: onSend,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: sending
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : Text(context.tr('Send request to $artistName', 'ابعتي الطلب لـ $artistName'),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// Sheets
// =========================================================================
class _PlaceSheet extends StatefulWidget {
  const _PlaceSheet({required this.place, required this.area, required this.address, required this.artist});
  final String place;
  final String? area;
  final String address;
  final ArtistProfile artist;

  @override
  State<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<_PlaceSheet> {
  late String _place = widget.place;
  late String? _area = widget.artist.areas.contains(widget.area) ? widget.area : null;
  late final _address = TextEditingController(text: widget.address);
  String? _error;
  bool _locating = false;

  /// GPS -> Nominatim (REST) -> street address in the field.
  Future<void> _useLocation() async {
    final arabic = context.isAr;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final pos = await AddressService.currentPosition();
      final address = await AddressService.addressFor(pos.latitude, pos.longitude, arabic: arabic);
      if (!mounted) return;
      if (address == null) {
        setState(() => _error = context.trRead('Couldn\'t find the address – please type it.',
            'مقدرناش نلاقي العنوان – اكتبيه.'));
      } else {
        // The building / floor usually still needs adding by hand.
        _address.text = address;
      }
    } catch (e) {
      if (mounted) setState(() => _error = e is StateError ? e.message : e.toString());
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _save() {
    final text = _address.text.trim();
    if (widget.artist.areas.isNotEmpty && _area == null) {
      setState(() => _error = context.trRead('Pick your area.', 'اختاري منطقتك.'));
      return;
    }
    if (text.length < 5) {
      setState(() => _error = context.trRead('Write the full address (building, street, area).',
          'اكتبي العنوان كامل (العمارة، الشارع، المنطقة).'));
      return;
    }
    Navigator.pop<(String, String?, String)>(context, (_place, _area, text));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('Where?', 'فين؟'), style: ZType.display(size: 28, color: t.colorScheme.onSurface)),
            const SizedBox(height: 14),
            Row(
              children: [
                PillChoice(
                  label: context.tr('At home', 'في البيت'),
                  selected: _place == 'home',
                  onTap: () => setState(() => _place = 'home'),
                ),
                const SizedBox(width: 8),
                PillChoice(
                  label: context.tr('At the venue', 'في القاعة'),
                  selected: _place == 'venue',
                  onTap: () => setState(() => _place = 'venue'),
                ),
              ],
            ),
            if (widget.artist.areas.isNotEmpty) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _area,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.tr('Area', 'المنطقة'),
                  prefixIcon: const Icon(Icons.map_outlined),
                ),
                items: [
                  for (final a in widget.artist.areas)
                    DropdownMenuItem(
                      value: a,
                      child: Text(
                        '$a · ${widget.artist.travelFeeFor(a) > 0 ? egp(widget.artist.travelFeeFor(a)) : context.tr('free travel', 'انتقال مجاني')}',
                      ),
                    ),
                ],
                onChanged: (a) => setState(() {
                  _area = a;
                  _error = null;
                }),
              ),
              const SizedBox(height: 4),
              Text(
                context.tr('${widget.artist.displayName} travels to these areas only.',
                    '${widget.artist.displayName} بتروح المناطق دي بس.'),
                style: ZType.ui(size: 12, color: ZColors.muted),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _address,
              autofocus: widget.artist.areas.isEmpty,
              minLines: 2,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _place == 'venue'
                    ? context.tr('Venue name and address', 'اسم القاعة وعنوانها')
                    : context.tr('Home address', 'عنوان البيت'),
                hintText: context.tr('Building, street, area', 'العمارة، الشارع، المنطقة'),
                errorText: _error,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _locating ? null : _useLocation,
                icon: _locating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location_rounded, size: 18),
                label: Text(_locating
                    ? context.tr('Finding your address…', 'بندوّر على عنوانك…')
                    : context.tr('Use my current location', 'استخدمي مكاني الحالي')),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _save, child: Text(context.tr('Save', 'حفظ'))),
          ],
        ),
      ),
    );
  }
}

class _PersonSheet extends StatefulWidget {
  const _PersonSheet({
    required this.artist,
    required this.person,
    required this.defaultTime,
    required this.canDelete,
  });

  final ArtistProfile artist;
  final OccasionPerson? person;
  final String? defaultTime;
  final bool canDelete;

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  late String _roleId = widget.person?.roleId ?? 'bride';
  late final _name = TextEditingController(text: widget.person?.name ?? '');
  late final Set<String> _services = {...?widget.person?.serviceIds};
  late String _time = (widget.person?.time.isNotEmpty ?? false) ? widget.person!.time : (widget.defaultTime ?? '');
  bool _showErrors = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final current = BookingDraft.parseTime(_time);
    final picked = await showTimePicker(
      context: context,
      initialTime: current == null ? const TimeOfDay(hour: 15, minute: 0) : TimeOfDay(hour: current.$1, minute: current.$2),
      helpText: context.trRead('Getting ready at', 'هتجهز الساعة'),
    );
    if (picked != null && mounted) {
      setState(() => _time = BookingDraft.formatTime(picked.hour, picked.minute));
    }
  }

  void _save() {
    if (_services.isEmpty || BookingDraft.parseTime(_time) == null) {
      setState(() => _showErrors = true);
      return;
    }
    Navigator.pop<({OccasionPerson? person, bool delete})>(
      context,
      (
        person: OccasionPerson(
          name: _name.text.trim(),
          roleId: _roleId,
          // Keep the artist's order, not the tap order.
          serviceIds: [for (final s in widget.artist.services) if (_services.contains(s.id)) s.id],
          time: _time,
        ),
        delete: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final arabic = context.isAr;
    final timeText = _timeLabel(context, _time);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.person == null ? context.tr('Add person', 'ضيفي شخص') : context.tr('Edit person', 'تعديل'),
                  style: ZType.display(size: 28, color: t.colorScheme.onSurface)),
              const SizedBox(height: 14),
              Text(context.tr('Who is she?', 'مين هي؟'), style: ZType.ui(size: 13, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in PersonRole.all)
                    PillChoice(
                      label: r.label(arabic),
                      selected: _roleId == r.id,
                      onTap: () => setState(() => _roleId = r.id),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: context.tr('Name (optional)', 'الاسم (اختياري)'),
                  prefixIcon: const Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 16),
              Text(context.tr('Services', 'الخدمات'), style: ZType.ui(size: 13, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in widget.artist.services)
                    PillChoice(
                      label: '${s.name} · ${s.priceMax > s.priceMin ? '${egp(s.priceMin)}+' : egp(s.priceMin)}',
                      selected: _services.contains(s.id),
                      onTap: () => setState(() {
                        if (!_services.remove(s.id)) _services.add(s.id);
                      }),
                    ),
                ],
              ),
              if (_showErrors && _services.isEmpty)
                _ErrorText(context.tr('Choose at least one service.', 'اختاري خدمة واحدة على الأقل.')),
              const SizedBox(height: 16),
              Text(context.tr('Getting ready at', 'هتجهز الساعة'), style: ZType.ui(size: 13, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule),
                label: Text(timeText ?? context.tr('Pick a time', 'اختاري الساعة')),
              ),
              if (_showErrors && BookingDraft.parseTime(_time) == null)
                _ErrorText(context.tr('Pick a time.', 'اختاري الساعة.')),
              const SizedBox(height: 18),
              Row(
                children: [
                  if (widget.canDelete) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop<({OccasionPerson? person, bool delete})>(
                          context,
                          (person: null, delete: true),
                        ),
                        style: OutlinedButton.styleFrom(foregroundColor: ZColors.danger),
                        child: Text(context.tr('Remove', 'شيلي')),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(onPressed: _save, child: Text(context.tr('Save', 'حفظ'))),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// Sent
// =========================================================================
class _SentView extends StatelessWidget {
  const _SentView({required this.artistName, required this.bookingId});
  final String artistName;
  final String bookingId;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(color: ZColors.blush, shape: BoxShape.circle),
                      child: const Icon(Icons.check_rounded, size: 46, color: ZColors.rosewood),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text.rich(
                    TextSpan(
                      style: ZType.display(size: 38, color: t.colorScheme.onSurface),
                      children: [
                        TextSpan(text: context.tr('Request ', 'الطلب ')),
                        TextSpan(
                          text: context.tr('sent', 'اتبعت'),
                          style: ZType.display(size: 38, color: ZColors.rosewood, italic: true),
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.tr(
                      '$artistName will reply with an offer. We\'ll notify you as soon as she does.',
                      '$artistName هترد بعرض سعر، وهنبعتلك إشعار أول ما ترد.',
                    ),
                    textAlign: TextAlign.center,
                    style: ZType.ui(size: 15, color: t.hintColor).copyWith(height: 1.5),
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: () => context.go('/client/discover'),
                    child: Text(context.tr('Back to Home', 'رجوع للرئيسية')),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => context.push('/booking/$bookingId'),
                    child: Text(context.tr('View booking', 'شوفي الحجز')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
