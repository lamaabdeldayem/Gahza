// lib/features/artist/requests_screen.dart
//
// The artist's inbox, live from ArtistScope's StreamProvider: new requests
// and counter-offers that need an answer, upcoming bookings, and the past.
// The header shows simple booking analytics (Artist Pro idea).
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';
import '../common/booking_widgets.dart';

class RequestsScreen extends StatelessWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<List<Booking>>>();
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('Requests', 'الطلبات')),
          bottom: TabBar(tabs: [
            Tab(text: context.tr('To answer', 'محتاجة رد')),
            Tab(text: context.tr('Upcoming', 'الجاية')),
            Tab(text: context.tr('Past', 'السابقة')),
          ]),
        ),
        body: live.when(
          data: (all) {
            final pending = all
                .where((b) => b.status == BookingStatus.requested ||
                    b.status == BookingStatus.countered ||
                    b.status == BookingStatus.offered)
                .toList()
              ..sort((a, b) => a.date.compareTo(b.date));
            final upcoming = all
                .where((b) => b.status.step >= 0 && b.status != BookingStatus.completed)
                .toList()
              ..sort((a, b) => a.date.compareTo(b.date));
            final past = all.where((b) => b.status.isClosed).toList();
            return TabBarView(children: [
              _List(
                header: _Stats(all: all),
                bookings: pending,
                empty: EmptyState(
                  icon: Icons.inbox_outlined,
                  title: context.tr('No new requests', 'مفيش طلبات جديدة'),
                  message: context.tr(
                      'Keep your portfolio and calendar up to date – the AI matcher sends clients your way.',
                      'حدّثي شغلك والكالندر – الذكاء الاصطناعي بيرشحك للعميلات.'),
                ),
              ),
              _List(
                bookings: upcoming,
                empty: EmptyState(
                  icon: Icons.event_available,
                  title: context.tr('No confirmed bookings yet', 'مفيش حجوزات مؤكدة لسه'),
                ),
              ),
              _List(
                bookings: past,
                empty: EmptyState(icon: Icons.history, title: context.tr('Nothing here yet', 'مفيش حاجة هنا لسه')),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.bookings, required this.empty, this.header});
  final List<Booking> bookings;
  final Widget empty;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ?header,
        if (bookings.isEmpty) empty,
        for (final b in bookings)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: BookingCard(booking: b, asArtist: true),
          ),
      ],
    );
  }
}

/// This month's earnings and the acceptance numbers.
class _Stats extends StatelessWidget {
  const _Stats({required this.all});
  final List<Booking> all;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonth = all.where((b) =>
        b.status == BookingStatus.completed && b.date.year == now.year && b.date.month == now.month);
    final earned = thisMonth.fold<double>(0, (s, b) => s + b.total);
    final confirmed = all.where((b) => b.status.step >= 0).length;
    final answered = all.where((b) => b.status != BookingStatus.requested).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        _Stat(
          icon: Icons.payments_outlined,
          value: egp(earned),
          label: context.tr('Earned this month', 'دخل الشهر ده'),
          color: ZColors.success,
        ),
        const SizedBox(width: 8),
        _Stat(
          icon: Icons.event_available,
          value: '$confirmed',
          label: context.tr('Confirmed', 'مؤكدة'),
          color: ZColors.rose,
        ),
        const SizedBox(width: 8),
        _Stat(
          icon: Icons.mark_email_read_outlined,
          value: all.isEmpty ? '–' : '${(answered * 100 / all.length).round()}%',
          label: context.tr('Answered', 'اترد عليها'),
          color: ZColors.gold,
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label, required this.color});
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          color: color.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(height: 6),
                FittedBox(
                  child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
              ],
            ),
          ),
        ),
      );
}
