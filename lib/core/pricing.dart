// lib/core/pricing.dart
//
// Pure pricing rules (no Firebase), so they are unit-tested:
//  * the price range of a group booking from the artist's menu
//  * the travel fee from the artist's base fee and the route distance
//  * the simulated deposit and the platform commission (business model)
import '../models/artist.dart';
import '../models/booking.dart';
import 'constants.dart';

class PriceRange {
  const PriceRange(this.min, this.max);
  final double min;
  final double max;

  bool get isEmpty => max <= 0;

  /// Mid-point, used to pre-fill the artist's offer.
  double get mid => ((min + max) / 2).roundToDouble();

  String format() => min == max
      ? 'EGP ${min.toStringAsFixed(0)}'
      : 'EGP ${min.toStringAsFixed(0)}–${max.toStringAsFixed(0)}';
}

class Pricing {
  Pricing._();

  /// Free kilometres included in the artist's base travel fee.
  static const freeKm = 10.0;

  /// Extra charge per km beyond [freeKm].
  static const perKm = 6.0;

  /// Sum of each person's services, using the artist's min / max prices.
  /// Services the artist doesn't offer are ignored.
  static PriceRange estimate(ArtistProfile artist, List<OccasionPerson> people) {
    var min = 0.0;
    var max = 0.0;
    for (final p in people) {
      for (final id in p.serviceIds) {
        for (final s in artist.services) {
          if (s.id == id) {
            min += s.priceMin;
            max += s.priceMax;
          }
        }
      }
    }
    return PriceRange(min, max);
  }

  /// Total minutes of work for the whole group.
  static int minutes(ArtistProfile artist, List<OccasionPerson> people) {
    var total = 0;
    for (final p in people) {
      for (final id in p.serviceIds) {
        for (final s in artist.services) {
          if (s.id == id) total += s.minutes;
        }
      }
    }
    return total;
  }

  /// Base fee + [perKm] for every km beyond [freeKm], rounded to 5 EGP.
  /// [km] is null when the distance is unknown (no GPS): base fee only.
  static double travelFee(double baseFee, double? km) {
    if (km == null || km <= freeKm) return baseFee;
    final fee = baseFee + (km - freeKm) * perKm;
    return (fee / 5).roundToDouble() * 5;
  }

  /// Deposit the client pays to confirm (simulated).
  static double deposit(double total) => (total * AppConst.depositRate).roundToDouble();

  /// Zaffa's commission, taken from the deposit.
  static double commission(double total) => (total * AppConst.commissionRate).roundToDouble();
}
