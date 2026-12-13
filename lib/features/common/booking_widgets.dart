// lib/features/common/booking_widgets.dart
//
// Booking UI shared by the client and artist screens: status chips, list
// cards, the live progress tracker, star ratings and formatting helpers.
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';

String egp(num n) => 'EGP ${NumberFormat.decimalPattern('en').format(n.round())}';

String fmtDay(BuildContext context, DateTime d) =>
    DateFormat('EEE d MMM yyyy', context.isAr ? 'ar' : 'en').format(d);

String fmtTime(BuildContext context, DateTime d) =>
    DateFormat('h:mm a', context.isAr ? 'ar' : 'en').format(d);

String statusLabel(BuildContext context, BookingStatus s) => switch (s) {
      BookingStatus.requested => context.tr('Requested', 'طلب جديد'),
      BookingStatus.offered => context.tr('Offer sent', 'في عرض سعر'),
      BookingStatus.countered => context.tr('Counter-offer', 'عرض مضاد'),
      BookingStatus.confirmed => context.tr('Confirmed', 'مؤكد'),
      BookingStatus.onTheWay => context.tr('On the way', 'في الطريق'),
      BookingStatus.arrived => context.tr('Arrived', 'وصلت'),
      BookingStatus.completed => context.tr('Completed', 'خلص'),
      BookingStatus.declined => context.tr('Declined', 'اترفض'),
      BookingStatus.cancelled => context.tr('Cancelled', 'اتلغى'),
    };

Color statusColor(BookingStatus s) => switch (s) {
      BookingStatus.requested || BookingStatus.countered => ZColors.warning,
      BookingStatus.offered => ZColors.gold,
      BookingStatus.confirmed || BookingStatus.onTheWay || BookingStatus.arrived => ZColors.rose,
      BookingStatus.completed => ZColors.success,
      BookingStatus.declined || BookingStatus.cancelled => Colors.grey,
    };

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        statusLabel(context, status),
        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

/// One booking in a list. [asArtist] shows the client instead of the artist.
class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.booking, required this.asArtist});
  final Booking booking;
  final bool asArtist;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final ar = context.isAr;
    final occ = OccasionType.byId(b.occasionType);
    final name = asArtist ? b.clientName : b.artistName;
    final photo = asArtist ? b.clientPhotoUrl : b.artistPhotoUrl;
    final t = Theme.of(context);
    final needsMe = asArtist ? b.waitingForArtist : b.waitingForClient;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/booking/${b.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Avatar(url: photo, name: name, radius: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                        StatusChip(b.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${occ.emoji} ${occ.label(ar)} · ${fmtDay(context, b.date)}',
                        style: TextStyle(color: t.hintColor)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.groups_2_outlined, size: 16, color: t.hintColor),
                        const SizedBox(width: 4),
                        Text(
                          '${b.people.length} · ${b.serviceCount} ${context.tr('services', 'خدمات')}',
                          style: TextStyle(color: t.hintColor, fontSize: 13),
                        ),
                        const Spacer(),
                        if (b.price != null)
                          Text(egp(b.total),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, color: t.colorScheme.primary)),
                      ],
                    ),
                    if (needsMe) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.bolt, size: 16, color: ZColors.warning),
                          const SizedBox(width: 4),
                          Text(context.tr('Your turn', 'دورك ترد'),
                              style: const TextStyle(
                                  color: ZColors.warning, fontWeight: FontWeight.w700, fontSize: 13)),
                        ],
                      ),
                    ],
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

/// Confirmed → On the way → Arrived (QR) → Completed, updating live.
class StatusTracker extends StatelessWidget {
  const StatusTracker({super.key, required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final step = booking.status.step;
    final labels = [
      context.tr('Confirmed', 'مؤكد'),
      context.tr('On the way', 'في الطريق'),
      context.tr('Arrived', 'وصلت'),
      context.tr('Completed', 'خلص'),
    ];
    const icons = [
      Icons.verified_outlined,
      Icons.directions_car_outlined,
      Icons.qr_code_2,
      Icons.celebration_outlined,
    ];
    final primary = Theme.of(context).colorScheme.primary;
    final off = Theme.of(context).hintColor.withValues(alpha: 0.3);
    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutBack,
                  width: i == step ? 44 : 36,
                  height: i == step ? 44 : 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= step ? primary : off,
                  ),
                  child: Icon(icons[i], color: Colors.white, size: 20),
                ),
                const SizedBox(height: 6),
                Text(labels[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: i == step ? FontWeight.w800 : FontWeight.w500,
                    )),
              ],
            ),
          ),
          if (i < 3)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                height: 3,
                margin: const EdgeInsets.only(bottom: 22),
                color: i < step ? primary : off,
              ),
            ),
        ],
      ],
    );
  }
}

class Stars extends StatelessWidget {
  const Stars({super.key, required this.rating, this.size = 16});
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i
                ? Icons.star_rounded
                : rating >= i - 0.5
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded,
            size: size,
            color: ZColors.gold,
          ),
      ],
    );
  }
}

/// "4.8 ★ (23)" or "New".
class RatingLabel extends StatelessWidget {
  const RatingLabel({super.key, required this.rating, required this.count});
  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) {
      return Text(context.tr('New', 'جديدة'),
          style: const TextStyle(color: ZColors.gold, fontWeight: FontWeight.w700));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, color: ZColors.gold, size: 18),
        const SizedBox(width: 2),
        Text(rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w800)),
        Text(' ($count)', style: TextStyle(color: Theme.of(context).hintColor)),
      ],
    );
  }
}

/// Small ✓ badge for admin-verified artists.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: context.tr('Verified by Zaffa', 'موثّقة من زفّة'),
        child: Icon(Icons.verified, size: size, color: const Color(0xFF3B82F6)),
      );
}

/// Asks "are you sure?"; returns true on yes.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  required String yes,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(ctx.tr('Back', 'رجوع')),
        ),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: ZColors.danger) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Splits bookings into "active" and "past" for the list tabs.
({List<Booking> active, List<Booking> past}) splitBookings(List<Booking> all) {
  final active = all.where((b) => b.status.isActive).toList()
    ..sort((a, b) => a.date.compareTo(b.date)); // soonest first
  final past = all.where((b) => b.status.isClosed).toList(); // newest first
  return (active: active, past: past);
}
