// lib/models/booking_flow.dart
//
// The booking workflow in one place (requirement J). Every screen asks this
// class which status changes a client or an artist may make, so the app and
// the Firestore rules agree:
//
//   requested ─artist─▶ offered ─client─▶ confirmed (deposit) ─artist─▶ on_the_way
//       │                 ▲   │                                         │
//       │ artist          │   └─client─▶ countered ─artist─┘            ▼
//       ▼                 └─────────────────────────────────    arrived (QR) ─▶ completed
//   declined          client can cancel before "on the way"
import '../core/constants.dart';
import 'booking.dart';

enum BookingActor { client, artist }

class BookingFlow {
  BookingFlow._();

  static const Map<BookingStatus, Set<BookingStatus>> _artist = {
    BookingStatus.requested: {BookingStatus.offered, BookingStatus.declined},
    BookingStatus.countered: {BookingStatus.offered, BookingStatus.declined},
    BookingStatus.confirmed: {BookingStatus.onTheWay},
    BookingStatus.onTheWay: {BookingStatus.arrived},
    BookingStatus.arrived: {BookingStatus.completed},
  };

  static const Map<BookingStatus, Set<BookingStatus>> _client = {
    BookingStatus.requested: {BookingStatus.cancelled},
    BookingStatus.offered: {BookingStatus.confirmed, BookingStatus.countered, BookingStatus.cancelled},
    BookingStatus.countered: {BookingStatus.cancelled},
    BookingStatus.confirmed: {BookingStatus.cancelled},
  };

  /// Statuses [by] may move a booking to from [from].
  static Set<BookingStatus> nextFor(BookingStatus from, BookingActor by) =>
      (by == BookingActor.artist ? _artist : _client)[from] ?? const {};

  static bool canTransition(BookingStatus from, BookingStatus to, BookingActor by) =>
      nextFor(from, by).contains(to);

  /// Who has to do something next (null when the booking is closed).
  static BookingActor? waitingOn(BookingStatus s) => switch (s) {
        BookingStatus.requested || BookingStatus.countered => BookingActor.artist,
        BookingStatus.offered => BookingActor.client,
        BookingStatus.confirmed || BookingStatus.onTheWay || BookingStatus.arrived => BookingActor.artist,
        BookingStatus.completed || BookingStatus.declined || BookingStatus.cancelled => null,
      };

  /// Deposit for an agreed total, rounded to the pound (simulated payment).
  static double deposit(double total) => (total * AppConst.depositRate).roundToDouble();

  /// The steps shown on the live status timeline (design 06).
  static const timeline = [
    BookingStatus.requested,
    BookingStatus.offered,
    BookingStatus.confirmed,
    BookingStatus.onTheWay,
    BookingStatus.arrived,
    BookingStatus.completed,
  ];

  /// Where [s] sits on [timeline]; -1 for declined / cancelled.
  static int timelineIndex(BookingStatus s) => switch (s) {
        BookingStatus.requested => 0,
        BookingStatus.offered || BookingStatus.countered => 1,
        BookingStatus.confirmed => 2,
        BookingStatus.onTheWay => 3,
        BookingStatus.arrived => 4,
        BookingStatus.completed => 5,
        BookingStatus.declined || BookingStatus.cancelled => -1,
      };
}
