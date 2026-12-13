// lib/features/client/bookings/my_bookings_screen.dart
//
// Client "Bookings" tab. Live list from a StreamProvider (requirement D):
// when the artist sends an offer on another phone, the card changes here
// without refreshing. Upcoming / Past tabs, skeleton / empty / error states.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../core/format.dart';
import '../../../core/l10n.dart';
import '../../../core/live_data.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../models/booking.dart';
import '../../../models/booking_flow.dart';
import '../../../providers/session_provider.dart';
import '../../../repositories/booking_repository.dart';
import '../../booking/booking_widgets.dart';
import '../artist_widgets.dart';

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  int _attempt = 0;
  int _tab = 0; // 0 upcoming, 1 past

  @override
  Widget build(BuildContext context) {
    final uid = context.select<SessionProvider, String?>((s) => s.uid) ?? '';
    return StreamProvider<LiveData<List<Booking>>>(
      key: ValueKey('$uid#$_attempt'),
      create: (_) => BookingRepository.watchClientBookings(uid).asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, error) => LiveData.failed(error),
      child: Scaffold(
        appBar: AppBar(title: Text(context.tr('My bookings', 'حجوزاتي'))),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: SegmentedTabs(
                    labels: [context.tr('Upcoming', 'الجاية'), context.tr('Past', 'اللي فاتت')],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                ),
                Expanded(
                  child: _BookingList(
                    past: _tab == 1,
                    onRetry: () => setState(() => _attempt++),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BookingList extends StatelessWidget {
  const _BookingList({required this.past, required this.onRetry});
  final bool past;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveData<List<Booking>>>();
    switch (live.status) {
      case LiveStatus.loading:
        return const SkeletonList();
      case LiveStatus.failed:
        return ErrorState(error: live.error ?? 'Unknown error', onRetry: onRetry);
      case LiveStatus.ready:
        final all = live.data ?? const <Booking>[];
        // Upcoming: still open, soonest first. Past: closed, newest first.
        final list = all.where((b) => past ? b.status.isClosed : b.status.isActive).toList()
          ..sort((a, b) => past ? b.date.compareTo(a.date) : a.date.compareTo(b.date));

        if (list.isEmpty) {
          return EmptyState(
            icon: past ? Icons.history_rounded : Icons.event_available_outlined,
            title: past
                ? context.tr('No past bookings', 'مفيش حجوزات قديمة')
                : context.tr('No bookings yet', 'لسه مفيش حجوزات'),
            message: past
                ? context.tr('Completed and cancelled bookings show up here.', 'الحجوزات اللي خلصت أو اتلغت بتظهر هنا.')
                : context.tr('Find an artist and send your first request.', 'اختاري أرتست وابعتي أول طلب.'),
            action: past
                ? null
                : FilledButton(
                    onPressed: () => context.go('/client/discover'),
                    child: Text(context.tr('Discover artists', 'اكتشفي الأرتستات')),
                  ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _BookingCard(booking: list[i]),
        );
    }
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final b = booking;
    final occasion = OccasionType.byId(b.occasionType).label(context.isAr);
    final people = b.people.length;
    final yourTurn = b.status == BookingStatus.offered;

    return Material(
      color: t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: yourTurn ? ZColors.rosewood : t.colorScheme.outlineVariant,
          width: yourTurn ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push('/booking/${b.id}'),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ArtistPhoto(url: b.artistPhotoUrl, name: b.artistName, size: 68, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(occasion, style: ZType.display(size: 21, color: t.colorScheme.onSurface)),
                    const SizedBox(height: 2),
                    Text(
                      '${b.artistName} · ${context.tr('$people ${people == 1 ? 'person' : 'people'}', '$people أشخاص')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ZType.ui(size: 12.5, weight: FontWeight.w600),
                    ),
                    Text(bookingWhen(context, b), style: ZType.ui(size: 12, color: t.hintColor)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        StatusPill(status: b.status, by: BookingActor.client),
                        const Spacer(),
                        if (b.price != null)
                          Text(egp(b.total), style: ZType.ui(size: 13, weight: FontWeight.w700)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
