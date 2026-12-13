// lib/providers/scopes.dart
//
// StreamProviders for the client and admin areas (requirement D), next to
// ArtistScope for artists. Each wraps a whole shell, so every tab reads the
// same live Firestore streams:
//   client: context.watch<Live<List<Booking>>>(), Live<List<ArtistProfile>>
//   admin:  Live<List<ArtistProfile>>, Live<List<Review>>
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/live.dart';
import '../models/artist.dart';
import '../models/booking.dart';
import '../models/review.dart';
import '../services/artist_repo.dart';
import '../services/booking_repo.dart';
import '../services/review_repo.dart';

class ClientScope extends StatelessWidget {
  const ClientScope({super.key, required this.uid, required this.child});
  final String uid;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // uid is empty for a moment while signing out; the streams stay idle.
    return MultiProvider(
      key: ValueKey(uid),
      providers: [
        liveProvider<List<Booking>>(
            () => uid.isEmpty ? const Stream.empty() : BookingRepo.watchForClient(uid)),
        liveProvider<List<ArtistProfile>>(
            () => uid.isEmpty ? const Stream.empty() : ArtistRepo.watchAll()),
      ],
      child: child,
    );
  }
}

class AdminScope extends StatelessWidget {
  const AdminScope({super.key, required this.uid, required this.child});
  final String uid;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      key: ValueKey(uid),
      providers: [
        liveProvider<List<ArtistProfile>>(
            () => uid.isEmpty ? const Stream.empty() : ArtistRepo.watchAll()),
        liveProvider<List<Review>>(
            () => uid.isEmpty ? const Stream.empty() : ReviewRepo.watchReported()),
      ],
      child: child,
    );
  }
}
