// lib/providers/artist_scope.dart
//
// Live data for the signed-in artist (requirement D: StreamProvider).
// Wraps the whole artist area, so the portfolio, calendar and profile tabs
// all read the same two Firestore streams and update in real time:
//   context.watch<Live<ArtistProfile>>()
//   context.watch<Live<List<PortfolioItem>>>()
//   context.watch<Live<List<Booking>>>()      (requests & bookings)
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/live.dart';
import '../models/artist.dart';
import '../models/booking.dart';
import '../services/artist_repo.dart';
import '../services/booking_repo.dart';

class ArtistScope extends StatelessWidget {
  const ArtistScope({super.key, required this.uid, required this.child});

  /// Empty for a moment while signing out; the streams then stay idle.
  final String uid;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      key: ValueKey(uid),
      providers: [
        StreamProvider<Live<ArtistProfile>>(
          create: (_) => uid.isEmpty ? const Stream.empty() : ArtistRepo.watchProfile(uid).live(),
          initialData: const Live.loading(),
          catchError: (_, e) => Live.error(e!),
        ),
        StreamProvider<Live<List<PortfolioItem>>>(
          create: (_) =>
              uid.isEmpty ? const Stream.empty() : ArtistRepo.watchPortfolio(uid).live(),
          initialData: const Live.loading(),
          catchError: (_, e) => Live.error(e!),
        ),
        // Incoming requests and upcoming bookings, live.
        liveProvider<List<Booking>>(
            () => uid.isEmpty ? const Stream.empty() : BookingRepo.watchForArtist(uid)),
      ],
      child: child,
    );
  }
}
