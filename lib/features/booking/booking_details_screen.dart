// lib/features/booking/booking_details_screen.dart
//
// /booking/:id — "06 · Live status" from the Gahza design, shared by the
// client and the artist. The booking streams from Firestore through a
// StreamProvider (requirement D), so every step the other person takes
// appears instantly (requirement J). Notifications open this screen.
//
// Client actions (Part 2): accept the offer + pay the demo deposit,
// counter-offer, cancel. The check-in QR code is shown from "confirmed".
// Artist actions live in Part 4's screens; a DEBUG-ONLY panel at the bottom
// lets the team test the whole flow before those screens exist.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/app_user.dart';
import '../../models/booking.dart';
import '../../models/booking_flow.dart';
import '../../providers/session_provider.dart';
import '../../repositories/booking_repository.dart';
import '../../services/location_service.dart';
import '../artist/studio_location_picker.dart' show PinPreviewMap;
import '../client/artist_widgets.dart';
import 'booking_sheets.dart';
import 'booking_widgets.dart';

class BookingDetailsScreen extends StatefulWidget {
  const BookingDetailsScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    return StreamProvider<LiveData<Booking?>>(
      key: ValueKey('${widget.bookingId}#$_attempt'),
      create: (_) => BookingRepository.watchBooking(widget.bookingId).asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, error) => LiveData.failed(error),
      child: Builder(builder: (context) {
        final live = context.watch<LiveData<Booking?>>();
        switch (live.status) {
          case LiveStatus.loading:
            return Scaffold(appBar: AppBar(), body: const SkeletonList(count: 4));
          case LiveStatus.failed:
            return Scaffold(
              appBar: AppBar(),
              body: ErrorState(error: live.error ?? 'Unknown error', onRetry: () => setState(() => _attempt++)),
            );
          case LiveStatus.ready:
            final booking = live.data;
            if (booking == null) {
              return Scaffold(
                appBar: AppBar(),
                body: EmptyState(
                  icon: Icons.event_busy_outlined,
                  title: context.tr('Booking not found', 'الحجز مش موجود'),
                ),
              );
            }
            return _BookingPage(booking: booking);
        }
      }),
    );
  }
}

class _BookingPage extends StatefulWidget {
  const _BookingPage({required this.booking});
  final Booking booking;

  @override
  State<_BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<_BookingPage> {
  bool _busy = false;

  Booking get _b => widget.booking;

  /// Runs an action with a spinner and a success / error message.
  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showSnack(context, done);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------ client
  Future<void> _accept() async {
    final paid = await showDepositSheet(
      context,
      amount: BookingFlow.deposit(_b.total),
      total: _b.total,
      onPay: () => BookingRepository.confirmWithDeposit(_b),
    );
    if (paid && mounted) {
      showSnack(context, context.trRead('Booking confirmed — see you on the day!', 'الحجز اتأكد — نشوفك يوم المناسبة!'));
    }
  }

  Future<void> _counter() async {
    final r = await showAmountSheet(
      context,
      title: context.trRead('Counter-offer', 'عرض مقابل'),
      subtitle: context.trRead(
        '${_b.artistName} offered ${egp(_b.total)} in total. Suggest your total (travel included).',
        '${_b.artistName} عرضت ${egp(_b.total)} إجمالي. اقترحي الإجمالي (شامل الانتقال).',
      ),
      action: context.trRead('Send counter-offer', 'ابعتي العرض'),
      initial: _b.total,
    );
    if (r == null || !mounted) return;
    await _run(
      () => BookingRepository.counter(_b, r.amount, note: r.note),
      context.trRead('Counter-offer sent', 'العرض اتبعت'),
    );
  }

  Future<void> _cancel() async {
    final reason = await askReason(
      context,
      title: context.trRead('Cancel this booking?', 'تلغي الحجز؟'),
      message: _b.depositPaid
          ? context.trRead('The artist will be notified. (Demo: the deposit is refunded.)',
              'الأرتست هيوصلها إشعار. (تجريبي: العربون بيرجع.)')
          : context.trRead('The artist will be notified.', 'الأرتست هيوصلها إشعار.'),
      confirm: context.trRead('Cancel booking', 'الغي الحجز'),
    );
    if (reason == null || !mounted) return;
    await _run(() => BookingRepository.cancel(_b, reason: reason), context.trRead('Booking cancelled', 'الحجز اتلغى'));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final role = context.select<SessionProvider, UserRole?>((s) => s.role);
    final by = role == UserRole.artist ? BookingActor.artist : BookingActor.client;
    final isClient = role == UserRole.client;
    final isArtist = role == UserRole.artist;
    final occasion = OccasionType.byId(_b.occasionType).label(context.isAr);
    final people = _b.people.length;
    final showQr = isClient &&
        _b.qrCode.isNotEmpty &&
        (_b.status == BookingStatus.confirmed || _b.status == BookingStatus.onTheWay);

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                // --------------------------------------------------- header
                Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('Back', 'رجوع'),
                      onPressed: () => context.canPop()
                          ? context.pop()
                          : context.go(isArtist ? '/artist/requests' : '/client/bookings'),
                      style: IconButton.styleFrom(
                        backgroundColor: t.colorScheme.surface,
                        fixedSize: const Size(44, 44),
                        side: BorderSide(color: t.colorScheme.outlineVariant),
                      ),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(occasion, style: ZType.display(size: 26, color: t.colorScheme.onSurface)),
                          Text(
                            '${bookingWhen(context, _b)} · ${context.tr('$people ${people == 1 ? 'person' : 'people'}', '$people أشخاص')}',
                            style: ZType.ui(size: 12, color: t.hintColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                _PartyCard(booking: _b, by: by),
                const SizedBox(height: 12),

                _ActionCard(
                  booking: _b,
                  by: by,
                  busy: _busy,
                  onAccept: isClient ? _accept : null,
                  onCounter: isClient ? _counter : null,
                  onCancel: isClient ? _cancel : null,
                  onReply: isArtist ? () => context.push('/artist/request/${_b.id}') : null,
                ),

                if (showQr) ...[
                  const SizedBox(height: 12),
                  _QrCard(code: _b.qrCode, artistName: _b.artistName),
                ],

                if (BookingFlow.timelineIndex(_b.status) >= 0) ...[
                  const SizedBox(height: 12),
                  SectionCard(child: _Timeline(booking: _b)),
                ],

                if (isClient && _b.status.step >= 0 && _b.studioLat != null) ...[
                  const SizedBox(height: 12),
                  _StudioCard(booking: _b),
                ],

                const SizedBox(height: 12),
                _DetailsCard(booking: _b),
                const SizedBox(height: 12),
                _PriceCard(booking: _b, by: by),

                if (_b.offers.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _OfferHistory(booking: _b, by: by),
                ],

                if (isArtist) ...[
                  const SizedBox(height: 16),
                  _ArtistDayOfCard(
                    booking: _b,
                    busy: _busy,
                    onTheWay: () => _run(() => BookingRepository.markOnTheWay(_b), 'Marked on the way'),
                    onScan: () => context.push('/booking/${_b.id}/scan'),
                    onArrived: () => _run(() => BookingRepository.markArrived(_b), 'Checked in'),
                    onCompleted: () => _run(() => BookingRepository.markCompleted(_b), 'Marked completed'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ========================================================================
// Cards
// ========================================================================
/// The artist's exact studio pin. A Cloud Function copies it onto the
/// booking once it is confirmed; before that the profile shows only the
/// general area.
class _StudioCard extends StatelessWidget {
  const _StudioCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final lat = booking.studioLat, lng = booking.studioLng;
    if (lat == null || lng == null) return const SizedBox.shrink();
    final area = LocationService.nearestArea(lat, lng);
    final km = LocationService.current.value == null
        ? null
        : Geolocator.distanceBetween(
                LocationService.current.value!.latitude, LocationService.current.value!.longitude, lat, lng) /
            1000;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.storefront_outlined, size: 17, color: ZColors.rosewoodDark),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  area == null
                      ? context.tr('Artist\'s studio', 'استوديو الأرتست')
                      : context.tr('Studio · $area', 'الاستوديو · $area'),
                  style: ZType.ui(size: 14, weight: FontWeight.w700),
                ),
              ),
              if (km != null)
                Text(context.tr('${LocationService.formatKm(km)} away', 'على بعد ${LocationService.formatKm(km)}'),
                    style: ZType.ui(size: 12.5, color: t.hintColor)),
            ],
          ),
          const SizedBox(height: 10),
          PinPreviewMap(point: LatLng(lat, lng), height: 150, directions: true),
          const SizedBox(height: 6),
          Text(
            context.tr('Shown now that your booking is confirmed.', 'العنوان ظاهر عشان الحجز اتأكد.'),
            style: ZType.ui(size: 12, color: t.hintColor),
          ),
        ],
      ),
    );
  }
}

class _PartyCard extends StatelessWidget {
  const _PartyCard({required this.booking, required this.by});
  final Booking booking;
  final BookingActor by;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final client = by == BookingActor.client;
    final name = client ? b.artistName : b.clientName;
    final photo = client ? b.artistPhotoUrl : b.clientPhotoUrl;

    return SectionCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(
        children: [
          ArtistAvatar(url: photo, name: name, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: client ? () => context.push('/artist/${b.artistId}') : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: ZType.ui(size: 15, weight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  StatusPill(status: b.status, by: by),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('Chat', 'شات'),
            onPressed: () => context.push('/chat/${b.id}'),
            style: IconButton.styleFrom(backgroundColor: ZColors.blush, fixedSize: const Size(44, 44)),
            icon: Badge(
              smallSize: 9,
              backgroundColor: ZColors.rosewood,
              isLabelVisible: b.hasUnreadFor(context.select<SessionProvider, String?>((s) => s.uid)),
              child: Icon(Icons.chat_bubble_outline, size: 19, color: ZColors.rosewoodDark),
            ),
          ),
        ],
      ),
    );
  }
}

/// What happens next, and the buttons for it (role-aware).
class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.booking,
    required this.by,
    required this.busy,
    this.onAccept,
    this.onCounter,
    this.onCancel,
    this.onReply,
  });

  final Booking booking;
  final BookingActor by;
  final bool busy;
  final VoidCallback? onAccept;
  final VoidCallback? onCounter;
  final VoidCallback? onCancel;

  /// Artist: opens the reply screen (offer / accept counter / decline).
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final client = by == BookingActor.client;
    final artist = b.artistName.isEmpty ? context.tr('Your artist', 'الأرتست') : b.artistName;

    // Texts per status.
    final (String title, String body) = switch (b.status) {
      BookingStatus.requested => client
          ? (context.tr("Waiting for $artist's offer", 'مستنيين عرض $artist'),
              context.tr("She'll reply with a price. We'll notify you.", 'هترد بسعر، وهنبعتلك إشعار.'))
          : (context.tr('New request', 'طلب جديد'),
              context.tr('Reply with your price or decline.', 'ردي بسعرك أو اعتذري.')),
      BookingStatus.offered => client
          ? (context.tr('$artist sent an offer', '$artist بعتت عرض'),
              context.tr('Accept and pay the 20% deposit to confirm, or suggest another price.',
                  'وافقي وادفعي ٢٠٪ عربون للتأكيد، أو اقترحي سعر تاني.'))
          : (context.tr('Offer sent', 'العرض اتبعت'),
              context.tr('Waiting for the client to accept.', 'مستنيين العميلة توافق.')),
      BookingStatus.countered => client
          ? (context.tr('Counter-offer sent', 'عرضك اتبعت'),
              context.tr('You suggested ${egp(b.clientCounter ?? 0)}. Waiting for $artist.',
                  'اقترحتي ${egp(b.clientCounter ?? 0)}. مستنيين $artist.'))
          : (context.tr('Counter-offer received', 'وصلك عرض مقابل'),
              context.tr('The client suggested ${egp(b.clientCounter ?? 0)}.', 'العميلة اقترحت ${egp(b.clientCounter ?? 0)}.')),
      BookingStatus.confirmed => client
          ? (context.tr('Booking confirmed', 'الحجز اتأكد'),
              context.tr('Deposit of ${egp(b.depositAmount)} paid. On the day, show your check-in code to $artist.',
                  'العربون ${egp(b.depositAmount)} اتدفع. يوم المناسبة وريها كود الدخول.'))
          : (context.tr('Booking confirmed', 'الحجز اتأكد'),
              context.tr('Deposit paid. Tap "On my way" on the day.', 'العربون اتدفع. يوم المناسبة دوسي "في الطريق".')),
      BookingStatus.onTheWay => (context.tr('$artist is on the way', '$artist في الطريق'),
          client
              ? context.tr('Get your check-in code ready.', 'جهّزي كود الدخول.')
              : context.tr('Scan the client\'s code when you arrive.', 'امسحي كود العميلة لما توصلي.')),
      BookingStatus.arrived => (context.tr('Checked in', 'وصلت'),
          context.tr('Enjoy your glam session!', 'استمتعي بالتجهيز!')),
      BookingStatus.completed => (context.tr('All done', 'خلصنا'),
          client
              ? context.tr('Hope you loved it. Leave a review for $artist.', 'نتمنى يكون عجبك. قيّمي $artist.')
              : context.tr('Great job! The client can now review you.', 'شغل حلو! العميلة تقدر تقيمك دلوقتي.')),
      BookingStatus.declined => (context.tr('Request declined', 'الطلب اترفض'),
          (b.declineReason ?? '').isNotEmpty
              ? b.declineReason!
              : context.tr("$artist can't make it this time.", '$artist مش هتقدر المرة دي.')),
      BookingStatus.cancelled => (context.tr('Booking cancelled', 'الحجز اتلغى'),
          (b.cancelReason ?? '').isNotEmpty ? b.cancelReason! : context.tr('This booking was cancelled.', 'الحجز ده اتلغى.')),
    };

    final yourTurn = BookingFlow.waitingOn(b.status) == by && b.status != BookingStatus.confirmed;
    final dark = yourTurn || b.status == BookingStatus.onTheWay;
    final fg = dark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final sub = dark ? const Color(0xFFDCCFDD) : Theme.of(context).hintColor;
    final canCancel = client && BookingFlow.canTransition(b.status, BookingStatus.cancelled, BookingActor.client);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? ZColors.aubergine : ZColors.blush,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: ZType.display(size: 24, color: fg)),
          const SizedBox(height: 4),
          Text(body, style: ZType.ui(size: 13.5, color: sub).copyWith(height: 1.45)),

          // Offer amount, big, when the client has to decide.
          if (client && b.status == BookingStatus.offered && b.price != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(egp(b.total), style: ZType.display(size: 34, color: Colors.white)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr('incl. ${egp(b.travelFee)} travel', 'شامل ${egp(b.travelFee)} انتقال'),
                    style: ZType.ui(size: 12, color: sub),
                  ),
                ),
              ],
            ),
            if ((b.lastArtistNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('"${b.lastArtistNote}"', style: ZType.ui(size: 13, color: Colors.white).copyWith(fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: busy ? null : onAccept,
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: ZColors.inkOnLight),
              child: Text(context.tr('Accept & pay ${egp(BookingFlow.deposit(b.total))} deposit',
                  'وافقي وادفعي ${egp(BookingFlow.deposit(b.total))} عربون')),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: busy ? null : onCounter,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0x73FFFFFF)),
              ),
              child: Text(context.tr('Suggest another price', 'اقترحي سعر تاني')),
            ),
          ],

          if (!client &&
              onReply != null &&
              (b.status == BookingStatus.requested || b.status == BookingStatus.countered)) ...[
            const SizedBox(height: 14),
            FilledButton(
              onPressed: onReply,
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: ZColors.inkOnLight),
              child: Text(b.status == BookingStatus.countered
                  ? context.tr('Answer the counter-offer', 'ردي على العرض')
                  : context.tr('Reply to request', 'ردي على الطلب')),
            ),
          ],

          if (client && b.status == BookingStatus.completed) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.push('/booking/${b.id}/review'),
              icon: const Icon(Icons.star_rounded),
              label: Text(context.tr('Leave a review', 'قيّمي')),
            ),
          ],

          if (client && b.status == BookingStatus.declined) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => context.go('/client/discover'),
              child: Text(context.tr('Find another artist', 'دوري على أرتست تانية')),
            ),
          ],

          if (canCancel) ...[
            const SizedBox(height: 4),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: busy ? null : onCancel,
                style: TextButton.styleFrom(foregroundColor: dark ? ZColors.pinkLight : ZColors.danger),
                child: Text(b.status == BookingStatus.confirmed
                    ? context.tr('Cancel booking', 'الغي الحجز')
                    : context.tr('Cancel request', 'الغي الطلب')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QrCard extends StatelessWidget {
  const _QrCard({required this.code, required this.artistName});
  final String code;
  final String artistName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: ZColors.aubergine, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          Container(
            width: 112,
            height: 112,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: QrImageView(
              data: code,
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
              semanticsLabel: 'Check-in QR code',
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('CHECK-IN CODE', 'كود الدخول'),
                    style: ZType.ui(size: 11, weight: FontWeight.w700, color: ZColors.pinkLight).copyWith(letterSpacing: 1.2)),
                const SizedBox(height: 4),
                Text(context.tr('Show this when $artistName arrives', 'وريه لـ $artistName لما توصل'),
                    style: ZType.display(size: 21, color: Colors.white)),
                const SizedBox(height: 4),
                Text(context.tr('Her scan confirms the visit and releases your deposit.', 'لما تمسحه بيتأكد إنها وصلت.'),
                    style: ZType.ui(size: 12, color: const Color(0xFFDCCFDD)).copyWith(height: 1.4)),
                const SizedBox(height: 6),
                SelectableText(
                  [for (var i = 0; i < code.length; i += 4) code.substring(i, (i + 4).clamp(0, code.length))].join(' '),
                  style: ZType.ui(size: 13, weight: FontWeight.w700, color: Colors.white).copyWith(letterSpacing: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Live status timeline (design 06): done steps filled, current one ringed.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final b = booking;
    final current = BookingFlow.timelineIndex(b.status);
    final steps = BookingFlow.timeline;
    final titles = [
      context.tr('Request sent', 'الطلب اتبعت'),
      b.price != null
          ? context.tr('Offer · ${egp(b.total)}', 'العرض · ${egp(b.total)}')
          : context.tr('Offer', 'العرض'),
      context.tr('Confirmed · deposit paid', 'اتأكد · العربون اتدفع'),
      context.tr('Artist on the way', 'الأرتست في الطريق'),
      context.tr('Arrived · QR check-in', 'وصلت · مسح الكود'),
      context.tr('Completed', 'خلص'),
    ];

    String? when(BookingStatus s) {
      final at = b.statusTimes[s.value] ??
          (s == BookingStatus.offered ? b.statusTimes[BookingStatus.countered.value] : null);
      return at == null ? null : DateFormat('d MMM, h:mm a').formatL(at);
    }

    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      _Dot(done: i < current || (i == current && b.status == BookingStatus.completed), current: i == current),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            color: i < current ? ZColors.rosewood : t.colorScheme.outlineVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14, top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(titles[i],
                            style: ZType.ui(
                              size: 14,
                              weight: FontWeight.w700,
                              color: i <= current ? t.colorScheme.onSurface : t.hintColor,
                            )),
                        if (when(steps[i]) case final w?)
                          Text(w, style: ZType.ui(size: 12, color: t.hintColor)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.done, required this.current});
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    if (done) {
      return Container(
        width: 22,
        height: 22,
        decoration: const BoxDecoration(color: ZColors.rosewood, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
      );
    }
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
        border: Border.all(
          color: current ? ZColors.rosewood : const Color(0xFFDCCFD3),
          width: current ? 6 : 2,
        ),
        boxShadow: current ? const [BoxShadow(color: Color(0x29B24A68), spreadRadius: 5)] : null,
      ),
    );
  }
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final b = booking;
    final arabic = context.isAr;

    String serviceName(String id) =>
        ServiceTemplate.byId(id)?.label(arabic) ?? id.replaceAll('_', ' ');

    Widget label(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Icon(icon, size: 15, color: t.hintColor),
              const SizedBox(width: 6),
              Text(text.toUpperCase(),
                  style: ZType.ui(size: 11, weight: FontWeight.w700, color: t.hintColor).copyWith(letterSpacing: 0.8)),
            ],
          ),
        );

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label(Icons.place_outlined, b.place == 'venue' ? context.tr('At the venue', 'في القاعة') : context.tr('At home', 'في البيت')),
          Text(b.location.address.isEmpty ? '—' : b.location.address, style: ZType.ui(size: 14, weight: FontWeight.w600)),
          const SizedBox(height: 14),
          label(Icons.people_outline, context.tr('Who is getting ready', 'مين هتجهز')),
          for (final p in b.people)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name.trim().isEmpty
                              ? PersonRole.byId(p.roleId).label(arabic)
                              : '${p.name} · ${PersonRole.byId(p.roleId).label(arabic)}',
                          style: ZType.ui(size: 14, weight: FontWeight.w700),
                        ),
                        Text(p.serviceIds.map(serviceName).join(' + '), style: ZType.ui(size: 12.5, color: t.hintColor)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: ZColors.blush, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      () {
                        final parts = p.time.split(':');
                        final h = int.tryParse(parts.first);
                        final m = parts.length > 1 ? int.tryParse(parts[1]) : null;
                        return h == null || m == null ? '—' : TimeOfDay(hour: h, minute: m).formatL(context);
                      }(),
                      style: ZType.ui(size: 12, weight: FontWeight.w700, color: ZColors.blushText),
                    ),
                  ),
                ],
              ),
            ),
          if (b.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            label(Icons.sticky_note_2_outlined, context.tr('Notes', 'ملاحظات')),
            Text(b.notes, style: ZType.ui(size: 13.5).copyWith(height: 1.45)),
          ],
          if (b.referencePhotoUrl != null) ...[
            const SizedBox(height: 14),
            label(Icons.auto_awesome, context.tr('Reference look', 'اللوك المطلوب')),
            GestureDetector(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  clipBehavior: Clip.antiAlias,
                  child: InteractiveViewer(child: netImage(b.referencePhotoUrl!, fit: BoxFit.contain)),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(width: 96, height: 112, child: netImage(b.referencePhotoUrl!)),
              ),
            ),
          ],
          if ((b.brief ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            label(Icons.auto_awesome, context.tr('AI booking brief', 'ملخص الحجز بالذكاء الاصطناعي')),
            Text(b.brief!, style: ZType.ui(size: 13.5).copyWith(height: 1.45)),
          ],
        ],
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.booking, required this.by});
  final Booking booking;
  final BookingActor by;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final b = booking;
    Widget row(String name, String value, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(name, style: ZType.ui(size: 13, color: bold ? null : t.hintColor, weight: bold ? FontWeight.w700 : FontWeight.w500))),
              Text(value, style: ZType.ui(size: bold ? 15 : 13, weight: FontWeight.w700)),
            ],
          ),
        );

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr('Price', 'السعر'), style: ZType.ui(size: 15, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (b.estimateMax > 0) row(context.tr('Estimate at request', 'التقدير وقت الطلب'), egpRange(b.estimateMin, b.estimateMax)),
          row(context.tr("Artist's offer", 'عرض الأرتست'), b.price == null ? context.tr('waiting', 'لسه') : egp(b.price!)),
          if (b.clientCounter != null)
            row(by == BookingActor.client ? context.tr('Your counter-offer', 'عرضك') : context.tr("Client's counter-offer", 'عرض العميلة'),
                egp(b.clientCounter!)),
          row(context.tr('Travel fee', 'الانتقال'), b.travelFee > 0 ? egp(b.travelFee) : context.tr('free', 'مجاناً')),
          if (b.price != null) ...[
            const Divider(height: 16),
            row(context.tr('Total', 'الإجمالي'), egp(b.total), bold: true),
          ],
          if (b.depositPaid) ...[
            row(context.tr('Deposit paid', 'العربون المدفوع'), egp(b.depositAmount)),
            row(context.tr('Left to pay on the day', 'الباقي يوم المناسبة'), egp(b.total - b.depositAmount)),
          ],
        ],
      ),
    );
  }
}

class _OfferHistory extends StatelessWidget {
  const _OfferHistory({required this.booking, required this.by});
  final Booking booking;
  final BookingActor by;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('Offers', 'العروض'), style: ZType.ui(size: 15, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final o in booking.offers)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(o.by == 'artist' ? Icons.brush_outlined : Icons.person_outline, size: 18, color: t.hintColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${o.by == 'artist' ? booking.artistName : (by == BookingActor.client ? context.tr('You', 'إنتي') : booking.clientName)} · ${egp(o.amount)}',
                          style: ZType.ui(size: 13.5, weight: FontWeight.w700),
                        ),
                        if ((o.note ?? '').isNotEmpty) Text(o.note!, style: ZType.ui(size: 12.5, color: t.hintColor)),
                      ],
                    ),
                  ),
                  Text(DateFormat('d MMM, h:mm a').formatL(o.at), style: ZType.ui(size: 11, color: t.hintColor)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The artist's day-of moves: on my way -> scan the client's QR (Part 5,
/// /booking/:id/scan) -> completed. "Simulate QR check-in" stays for debug
/// builds only (no camera on the web/emulator). Replying to requests has its
/// own screen.
class _ArtistDayOfCard extends StatelessWidget {
  const _ArtistDayOfCard({
    required this.booking,
    required this.busy,
    required this.onTheWay,
    required this.onScan,
    required this.onArrived,
    required this.onCompleted,
  });

  final Booking booking;
  final bool busy;
  final VoidCallback onTheWay;
  final VoidCallback onScan;
  final VoidCallback onArrived;
  final VoidCallback onCompleted;

  @override
  Widget build(BuildContext context) {
    final next = BookingFlow.nextFor(booking.status, BookingActor.artist)
        .difference({BookingStatus.offered, BookingStatus.declined});
    if (next.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr('ON THE DAY', 'يوم الحجز'),
              style: ZType.ui(size: 11, weight: FontWeight.w700, color: ZColors.rosewoodDark)
                  .copyWith(letterSpacing: 1.2)),
          const SizedBox(height: 10),
          if (next.contains(BookingStatus.onTheWay))
            FilledButton.icon(
              onPressed: busy ? null : onTheWay,
              icon: const Icon(Icons.directions_car_outlined),
              label: Text(context.tr('I\'m on my way', 'أنا في الطريق')),
            ),
          if (next.contains(BookingStatus.arrived)) ...[
            FilledButton.icon(
              onPressed: busy ? null : onScan,
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(context.tr('Scan client\'s QR to check in', 'امسحي الـ QR بتاع العميلة')),
            ),
            if (kDebugMode)
              TextButton(
                onPressed: busy ? null : onArrived,
                child: const Text('Simulate QR check-in (debug)'),
              ),
          ],
          if (next.contains(BookingStatus.completed))
            FilledButton.icon(
              onPressed: busy ? null : onCompleted,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(context.tr('Mark completed', 'خلصت')),
            ),
        ],
      ),
    );
  }
}
