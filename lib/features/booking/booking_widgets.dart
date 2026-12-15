// lib/features/booking/booking_widgets.dart
//
// Small pieces shared by My bookings, Booking details and (Part 4) the
// artist's requests: status pill, status wording, segmented tabs, dates.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../models/booking.dart';
import '../../models/booking_flow.dart';

/// "Fri, 12 Dec · 7:00 PM"
String bookingWhen(BuildContext context, Booking b) {
  final time = TimeOfDay.fromDateTime(b.date).formatL(context);
  return '${DateFormat('EEE, d MMM').formatL(b.date)} · $time';
}

/// The area part of a booking address. New bookings save "Area · street";
/// older ones "street, Area". "" when there is no address.
String areaOf(String address) {
  final a = address.trim();
  if (a.isEmpty) return '';
  if (a.contains(' · ')) return a.split(' · ').first.trim();
  return a.split(',').last.trim();
}

/// Short status text from the point of view of [by].
String statusLabel(BuildContext context, BookingStatus s, BookingActor by) {
  final client = by == BookingActor.client;
  return switch (s) {
    BookingStatus.requested => client
        ? context.tr('Waiting for offer', 'مستنية العرض')
        : context.tr('New request', 'طلب جديد'),
    BookingStatus.offered => client
        ? context.tr('Offer received', 'وصلك عرض')
        : context.tr('Offer sent', 'العرض اتبعت'),
    BookingStatus.countered => client
        ? context.tr('Counter-offer sent', 'عرضك اتبعت')
        : context.tr('Counter-offer', 'عرض مقابل'),
    BookingStatus.confirmed => context.tr('Confirmed', 'متأكد'),
    BookingStatus.onTheWay => context.tr('On the way', 'في الطريق'),
    BookingStatus.arrived => context.tr('Arrived', 'وصلت'),
    BookingStatus.completed => context.tr('Completed', 'خلص'),
    BookingStatus.declined => context.tr('Declined', 'اترفض'),
    BookingStatus.cancelled => context.tr('Cancelled', 'اتلغى'),
  };
}

/// Coloured pill for a status. "Your turn" states are rosewood.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status, required this.by});
  final BookingStatus status;
  final BookingActor by;

  @override
  Widget build(BuildContext context) {
    final yourTurn = BookingFlow.waitingOn(status) == by &&
        (status == BookingStatus.offered || status == BookingStatus.requested || status == BookingStatus.countered);
    final (Color bg, Color fg) = switch (status) {
      _ when yourTurn => (ZColors.rosewood, Colors.white),
      BookingStatus.confirmed => (ZColors.successBg, ZColors.success),
      BookingStatus.onTheWay || BookingStatus.arrived => (ZColors.aubergine, Colors.white),
      BookingStatus.completed => (ZColors.champagne, const Color(0xFF5A3A22)),
      BookingStatus.declined || BookingStatus.cancelled => (const Color(0xFFEFEAEA), ZColors.muted),
      _ => (ZColors.blush, ZColors.blushText),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(statusLabel(context, status, by),
          style: ZType.ui(size: 11.5, weight: FontWeight.w700, color: fg)),
    );
  }
}

/// Grey track with a white selected pill (design 04 tabs).
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF34223A) : const Color(0xFFF1EAE8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == index ? t.colorScheme.surface : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: i == index
                          ? const [BoxShadow(color: Color(0x14221A24), blurRadius: 3, offset: Offset(0, 1))]
                          : null,
                    ),
                    child: Text(labels[i],
                        style: ZType.ui(
                          size: 13,
                          weight: FontWeight.w700,
                          color: i == index ? t.colorScheme.onSurface : t.hintColor,
                        )),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// White rounded section card used on the booking screen.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}
