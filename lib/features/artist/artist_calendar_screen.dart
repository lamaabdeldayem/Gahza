// lib/features/artist/artist_calendar_screen.dart
//
// Artist "Calendar" tab — availability (Part 2, P2-06).
// Tap a future day to block / free it; blocked days can't be picked in the
// client's booking form. Days with an active booking get a rosewood dot.
// Both the artist document and her bookings stream live (requirement D).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/layout.dart';
import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/booking.dart';
import '../../models/booking_flow.dart';
import '../../providers/session_provider.dart';
import '../../repositories/artist_repository.dart';
import '../../repositories/booking_repository.dart';
import '../booking/booking_widgets.dart';

class ArtistCalendarScreen extends StatefulWidget {
  const ArtistCalendarScreen({super.key});

  @override
  State<ArtistCalendarScreen> createState() => _ArtistCalendarScreenState();
}

class _ArtistCalendarScreenState extends State<ArtistCalendarScreen> {
  int _attempt = 0;
  late final String _uid = context.read<SessionProvider>().uid ?? '';
  late final Stream<List<Booking>> _bookings = BookingRepository.watchArtistBookings(_uid);

  @override
  Widget build(BuildContext context) {
    return StreamProvider<LiveData<ArtistProfile?>>(
      key: ValueKey(_attempt),
      create: (_) => ArtistRepository.watchArtist(_uid).asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, error) => LiveData.failed(error),
      child: Scaffold(
        appBar: AppBar(title: Text(context.tr('Calendar', 'المواعيد'))),
        body: Builder(builder: (context) {
          final live = context.watch<LiveData<ArtistProfile?>>();
          switch (live.status) {
            case LiveStatus.loading:
              return const SkeletonList(count: 3);
            case LiveStatus.failed:
              return ErrorState(error: live.error ?? 'Unknown error', onRetry: () => setState(() => _attempt++));
            case LiveStatus.ready:
              final artist = live.data;
              if (artist == null) {
                return EmptyState(
                  icon: Icons.person_off_outlined,
                  title: context.tr('Finish your artist profile first', 'كمّلي بروفايلك الأول'),
                );
              }
              return ContentWidth(
                child: StreamBuilder<List<Booking>>(
                  stream: _bookings,
                  builder: (context, snap) => _CalendarBody(
                    artist: artist,
                    bookings: snap.data ?? const [],
                    bookingsError: snap.hasError,
                  ),
                ),
              );
          }
        }),
      ),
    );
  }
}

class _CalendarBody extends StatefulWidget {
  const _CalendarBody({required this.artist, required this.bookings, required this.bookingsError});
  final ArtistProfile artist;
  final List<Booking> bookings;
  final bool bookingsError;

  @override
  State<_CalendarBody> createState() => _CalendarBodyState();
}

class _CalendarBodyState extends State<_CalendarBody> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _savingDay;

  Future<void> _toggle(DateTime day, bool blocked, bool hasBooking) async {
    final key = ArtistProfile.dayKey(day);
    setState(() => _savingDay = key);
    try {
      await ArtistRepository.setDayBlocked(widget.artist.uid, day, !blocked);
      if (mounted && !blocked && hasBooking) {
        showSnack(context, context.trRead('Blocked. You already have a booking that day — it stays.',
            'اتقفل. عندك حجز اليوم ده — هيفضل موجود.'));
      }
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _savingDay = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final active = widget.bookings.where((b) => b.status.isActive).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final bookedDays = {for (final b in active) ArtistProfile.dayKey(b.date)};
    final upcoming = active.where((b) => !DateUtils.dateOnly(b.date).isBefore(today)).toList();

    final first = DateTime(_month.year, _month.month);
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    // Week starts on Saturday (common in Egypt): Sat=0 … Fri=6.
    final leading = (first.weekday + 1) % 7;
    final weekdays = context.isAr
        ? const ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج']
        : const ['Sa', 'Su', 'Mo', 'Tu', 'We', 'Th', 'Fr'];
    final canGoBack = !DateTime(_month.year, _month.month).isBefore(DateTime(today.year, today.month + 1));

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Text(
              context.tr('Tap a day to block it. Clients can\'t book blocked days.',
                  'دوسي على يوم عشان تقفليه. العملاء مش هيقدروا يحجزوه.'),
              style: ZType.ui(size: 13, color: t.hintColor),
            ),
            const SizedBox(height: 12),
            SectionCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: context.tr('Previous month', 'الشهر اللي فات'),
                        onPressed: canGoBack
                            ? () => setState(() => _month = DateTime(_month.year, _month.month - 1))
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(DateFormat('MMMM yyyy').formatL(_month),
                            textAlign: TextAlign.center, style: ZType.display(size: 24, color: t.colorScheme.onSurface)),
                      ),
                      IconButton(
                        tooltip: context.tr('Next month', 'الشهر الجاي'),
                        onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (final w in weekdays)
                        Expanded(
                          child: Center(
                            child: Text(w, style: ZType.ui(size: 12, weight: FontWeight.w700, color: t.hintColor)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                    ),
                    itemCount: leading + daysInMonth,
                    itemBuilder: (context, i) {
                      if (i < leading) return const SizedBox.shrink();
                      final day = DateTime(_month.year, _month.month, i - leading + 1);
                      final key = ArtistProfile.dayKey(day);
                      final past = day.isBefore(today);
                      final blocked = widget.artist.blockedDates.contains(key);
                      final booked = bookedDays.contains(key);
                      return _DayCell(
                        day: day.day,
                        isToday: DateUtils.isSameDay(day, today),
                        past: past,
                        blocked: blocked,
                        booked: booked,
                        saving: _savingDay == key,
                        onTap: past ? null : () => _toggle(day, blocked, booked),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      _Legend(color: ZColors.aubergine, label: context.tr('Blocked', 'مقفول')),
                      _Legend(color: ZColors.rosewood, label: context.tr('Has a booking', 'فيه حجز'), dot: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(context.tr('Upcoming bookings', 'الحجوزات الجاية'), style: ZType.ui(size: 15, weight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (widget.bookingsError)
              Text(context.tr("Couldn't load bookings.", 'مقدرناش نحمّل الحجوزات.'),
                  style: TextStyle(color: t.colorScheme.error))
            else if (upcoming.isEmpty)
              Text(context.tr('No upcoming bookings yet.', 'لسه مفيش حجوزات جاية.'), style: TextStyle(color: t.hintColor))
            else
              for (final b in upcoming)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: t.colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: t.colorScheme.outlineVariant),
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      onTap: () => context.push('/booking/${b.id}'),
                      title: Text('${OccasionType.byId(b.occasionType).label(context.isAr)} · ${b.clientName}',
                          style: ZType.ui(size: 14, weight: FontWeight.w700)),
                      subtitle: Text(bookingWhen(context, b), style: ZType.ui(size: 12, color: t.hintColor)),
                      trailing: StatusPill(status: b.status, by: BookingActor.artist),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.isToday,
    required this.past,
    required this.blocked,
    required this.booked,
    required this.saving,
    required this.onTap,
  });

  final int day;
  final bool isToday;
  final bool past;
  final bool blocked;
  final bool booked;
  final bool saving;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final bg = blocked ? ZColors.aubergine : Colors.transparent;
    final fg = blocked ? Colors.white : (past ? t.hintColor.withValues(alpha: 0.5) : t.colorScheme.onSurface);
    return Semantics(
      button: onTap != null,
      label: '$day${blocked ? ', blocked' : ''}${booked ? ', has a booking' : ''}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: isToday && !blocked ? const BorderSide(color: ZColors.rosewood, width: 1.5) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: saving ? null : onTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              saving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(localDigits(day),
                      style: ZType.ui(
                        size: 14,
                        weight: blocked || isToday ? FontWeight.w700 : FontWeight.w500,
                        color: fg,
                      ).copyWith(decoration: blocked ? TextDecoration.lineThrough : null, decorationColor: Colors.white)),
              if (booked)
                Positioned(
                  bottom: 5,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: blocked ? ZColors.pinkLight : ZColors.rosewood,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.dot = false});
  final Color color;
  final String label;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: dot ? 8 : 14,
          height: dot ? 8 : 14,
          decoration: BoxDecoration(
            color: color,
            shape: dot ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: dot ? null : BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: ZType.ui(size: 12, color: Theme.of(context).hintColor)),
      ],
    );
  }
}
