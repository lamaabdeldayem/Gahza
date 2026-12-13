// lib/features/client/client_bookings_screen.dart
//
// The client's bookings, live from ClientScope's StreamProvider: active
// (soonest first) and past.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';
import '../common/booking_widgets.dart';

class ClientBookingsScreen extends StatelessWidget {
  const ClientBookingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<List<Booking>>>();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('My bookings', 'حجوزاتي')),
          bottom: TabBar(tabs: [
            Tab(text: context.tr('Active', 'الحالية')),
            Tab(text: context.tr('Past', 'السابقة')),
          ]),
        ),
        body: live.when(
          data: (all) {
            final split = splitBookings(all);
            return TabBarView(children: [
              _List(
                bookings: split.active,
                empty: EmptyState(
                  icon: Icons.event_available,
                  title: context.tr('No bookings yet', 'مفيش حجوزات لسه'),
                  message: context.tr('Find an artist for your occasion and send a request.',
                      'دوري على أرتست لمناسبتك وابعتيلها طلب.'),
                  action: FilledButton(
                    onPressed: () => context.go('/client/discover'),
                    child: Text(context.tr('Discover artists', 'اكتشفي الأرتستس')),
                  ),
                ),
              ),
              _List(
                bookings: split.past,
                empty: EmptyState(
                  icon: Icons.history,
                  title: context.tr('Nothing here yet', 'مفيش حاجة هنا لسه'),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.bookings, required this.empty});
  final List<Booking> bookings;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) return empty;
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: bookings.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => BookingCard(booking: bookings[i], asArtist: false),
    );
  }
}
