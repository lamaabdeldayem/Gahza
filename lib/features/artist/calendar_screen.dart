// lib/features/artist/calendar_screen.dart
//
// Availability calendar: the artist taps a day to block / unblock it.
// Blocked days are stored in artists/{uid}.blockedDates (yyyy-MM-dd), so
// clients can't request them, and the month view updates live from the
// StreamProvider. Days with a confirmed booking (bookedDates, written by a
// Cloud Function) show in gold and can't be double-booked.
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/booking.dart';
import '../../providers/session_provider.dart';
import '../../services/artist_repo.dart';
import '../common/booking_widgets.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  late DateTime _month = DateTime(_today().year, _today().month);

  /// Days being saved right now (shown with a spinner, can't be re-tapped).
  final _saving = <String>{};

  Future<void> _toggle(DateTime day, bool blocked) async {
    final key = ArtistProfile.dayKey(day);
    setState(() => _saving.add(key));
    try {
      await ArtistRepo.setDayBlocked(context.read<SessionProvider>().uid!, day, !blocked);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<ArtistProfile>>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Availability', 'المواعيد المتاحة'))),
      body: live.when(
        data: (profile) => _body(context, profile),
      ),
    );
  }

  Widget _body(BuildContext context, ArtistProfile profile) {
    final locale = context.isAr ? 'ar' : 'en';
    final scheme = Theme.of(context).colorScheme;
    final today = _today();
    final first = DateTime(_month.year, _month.month);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    // Week starts on Saturday (Egypt).
    final leading = (first.weekday - DateTime.saturday) % 7;
    final blocked = profile.blockedDates.toSet();
    final booked = profile.bookedDates.toSet();
    final monthBookings = (context.watch<Live<List<Booking>>>().data ?? const <Booking>[])
        .where((b) =>
            b.status.step >= 0 &&
            b.status != BookingStatus.completed &&
            b.date.year == _month.year &&
            b.date.month == _month.month)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final blockedThisMonth = blocked
        .where((d) => d.startsWith('${_month.year}-${_month.month.toString().padLeft(2, '0')}-'))
        .length;
    final canGoBack = first.isAfter(DateTime(today.year, today.month));
    final weekdayNames = [
      for (var i = 0; i < 7; i++)
        DateFormat.E(locale).format(DateTime(2026, 1, 3 + i)), // 3 Jan 2026 is a Saturday
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('Previous month', 'الشهر اللي فات'),
                      onPressed: canGoBack ? () => _shiftMonth(-1) : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        DateFormat.yMMMM(locale).format(first),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('Next month', 'الشهر الجاي'),
                      onPressed: () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final w in weekdayNames)
                      Expanded(
                        child: Center(
                          child: Text(w,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).hintColor,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  children: [
                    for (var i = 0; i < leading; i++) const SizedBox(),
                    for (var d = 1; d <= daysInMonth; d++)
                      _DayCell(
                        day: DateTime(_month.year, _month.month, d),
                        today: today,
                        blocked: blocked.contains(
                            ArtistProfile.dayKey(DateTime(_month.year, _month.month, d))),
                        booked: booked.contains(
                            ArtistProfile.dayKey(DateTime(_month.year, _month.month, d))),
                        saving: _saving.contains(
                            ArtistProfile.dayKey(DateTime(_month.year, _month.month, d))),
                        onTap: _toggle,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            _Legend(color: scheme.primary.withValues(alpha: 0.10), border: scheme.primary.withValues(alpha: 0.35),
                label: context.tr('Available', 'متاحة')),
            _Legend(color: scheme.errorContainer, border: scheme.error.withValues(alpha: 0.5),
                label: context.tr('Blocked', 'مقفولة')),
            _Legend(color: ZColors.gold.withValues(alpha: 0.25), border: ZColors.gold,
                label: context.tr('Booked', 'محجوزة')),
          ],
        ),
        if (monthBookings.isNotEmpty) ...[
          SectionTitle(context.tr('Booked this month', 'الحجوزات الشهر ده')),
          for (final b in monthBookings)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: BookingCard(booking: b, asArtist: true),
            ),
        ],
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(context.tr(
                '$blockedThisMonth blocked day${blockedThisMonth == 1 ? '' : 's'} this month',
                '$blockedThisMonth يوم مقفول الشهر ده')),
            subtitle: Text(context.tr(
                'Tap a day to block or open it. Clients can\'t request blocked days.',
                'دوسي على اليوم عشان تقفليه أو تفتحيه. العميلات مش هيقدروا يحجزوا الأيام المقفولة.')),
          ),
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.blocked,
    required this.booked,
    required this.saving,
    required this.onTap,
  });

  final DateTime day;
  final DateTime today;
  final bool blocked;

  /// Has a confirmed booking: can't be toggled (set by the server).
  final bool booked;
  final bool saving;
  final Future<void> Function(DateTime day, bool blocked) onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final past = day.isBefore(today);
    final isToday = day == today;
    final bg = past
        ? Colors.transparent
        : booked
            ? ZColors.gold.withValues(alpha: 0.25)
            : blocked
            ? scheme.errorContainer
            : scheme.primary.withValues(alpha: 0.10);
    final fg = past
        ? Theme.of(context).disabledColor
        : blocked
            ? scheme.onErrorContainer
            : scheme.onSurface;

    return Semantics(
      button: !past,
      label: '${DateFormat.yMMMMd().format(day)}, ${booked ? 'booked' : blocked ? 'blocked' : 'available'}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: isToday ? BorderSide(color: scheme.primary, width: 2) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: past || saving || booked ? null : () => onTap(day, blocked),
          child: Center(
            child: saving
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(
                    '${day.day}',
                    style: TextStyle(
                      color: fg,
                      fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                      decoration: blocked && !past ? TextDecoration.lineThrough : null,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.border, required this.label});
  final Color color;
  final Color border;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: border),
          ),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}
