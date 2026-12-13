// lib/features/booking/booking_detail_screen.dart
//
// /booking/:id – one booking, seen by both people (requirement J). A
// StreamProvider watches the Firestore document, so when the artist sends
// an offer or scans the QR code the client's screen changes at once, and
// the other way round. Push notifications open this screen.
//
// What each person can do depends on the status:
//   artist  requested/countered → offer price · decline
//           confirmed → on my way (GPS + OSRM ETA) · on_the_way → scan QR
//           arrived → complete (releases the deposit)
//   client  offered → confirm & pay deposit (simulated) · counter-offer
//           requested..confirmed → cancel · confirmed/on_the_way → show QR
//           completed → review
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/payment.dart';
import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/booking.dart';
import '../../providers/session_provider.dart';
import '../../services/booking_repo.dart';
import '../../services/db.dart';
import '../../services/location_service.dart';
import '../../services/route_service.dart';
import '../client/artist_card.dart';
import '../common/booking_widgets.dart';
import '../common/photo_picker.dart';

class BookingDetailScreen extends StatelessWidget {
  const BookingDetailScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  Widget build(BuildContext context) {
    return StreamProvider<Live<Booking>>(
      key: ValueKey(bookingId),
      create: (_) => BookingRepo.watch(bookingId).live(),
      initialData: const Live.loading(),
      catchError: (_, e) => Live.error(e!),
      child: const _BookingPage(),
    );
  }
}

class _BookingPage extends StatelessWidget {
  const _BookingPage();

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<Booking>>();
    final uid = context.select<SessionProvider, String?>((s) => s.uid);
    if (!live.hasData) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('Booking', 'الحجز'))),
        body: live.when(data: (_) => const SizedBox(), loading: const SkeletonList(count: 4)),
      );
    }
    final b = live.data!;
    final asArtist = uid == b.artistId;
    final other = asArtist ? b.clientName : b.artistName;
    final occ = OccasionType.byId(b.occasionType);
    final ar = context.isAr;

    return Scaffold(
      appBar: AppBar(
        title: Text('${occ.emoji} ${occ.label(ar)}'),
        actions: [
          IconButton(
            tooltip: context.tr('Chat with $other', 'كلّمي $other'),
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: () => context.push('/booking/${b.id}/chat'),
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 840;
        final main = <Widget>[
          _Header(booking: b, asArtist: asArtist),
          const SizedBox(height: 12),
          _NextStep(booking: b, asArtist: asArtist),
          if (b.status.step >= 0) ...[
            const SizedBox(height: 16),
            StatusTracker(booking: b),
          ],
          if (b.status == BookingStatus.onTheWay) _EtaCard(booking: b),
          if (!asArtist && b.showsQr) _QrCard(booking: b),
          _PriceCard(booking: b),
        ];
        final side = <Widget>[
          if ((b.brief ?? '').isNotEmpty || asArtist) _BriefCard(booking: b, asArtist: asArtist),
          _PeopleCard(booking: b),
          if (b.referencePhotoUrl != null || b.styleTags.isNotEmpty || b.notes.isNotEmpty)
            _LookCard(booking: b),
          _PlaceCard(booking: b),
        ];
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ListView(padding: const EdgeInsets.all(16), children: main)),
              Expanded(child: ListView(padding: const EdgeInsets.all(16), children: side)),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [...main, ...side],
        );
      }),
      bottomNavigationBar: _Actions(booking: b, asArtist: asArtist),
    );
  }
}

// ---------------------------------------------------------------- sections

class _Header extends StatelessWidget {
  const _Header({required this.booking, required this.asArtist});
  final Booking booking;
  final bool asArtist;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final name = asArtist ? b.clientName : b.artistName;
    final photo = asArtist ? b.clientPhotoUrl : b.artistPhotoUrl;
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          GestureDetector(
            onTap: asArtist ? null : () => context.push('/artists/${b.artistId}'),
            child: Avatar(url: photo, name: name, radius: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                Text(asArtist ? context.tr('Client', 'العميلة') : context.tr('Your artist', 'الأرتست بتاعتك'),
                    style: TextStyle(color: t.hintColor)),
                const SizedBox(height: 4),
                Text('${fmtDay(context, b.date)} · ${fmtTime(context, b.date)}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          StatusChip(b.status),
        ]),
      ),
    );
  }
}

/// What happens next, in plain words, for this person.
class _NextStep extends StatelessWidget {
  const _NextStep({required this.booking, required this.asArtist});
  final Booking booking;
  final bool asArtist;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final (IconData icon, String text) = switch ((b.status, asArtist)) {
      (BookingStatus.requested, true) => (Icons.bolt, context.tr(
          'New request! Send your price or decline.', 'طلب جديد! ابعتي السعر أو اعتذري.')),
      (BookingStatus.requested, false) => (Icons.hourglass_top, context.tr(
          'Waiting for ${b.artistName} to reply with a price.', 'مستنيين ${b.artistName} ترد بالسعر.')),
      (BookingStatus.offered, true) => (Icons.hourglass_top, context.tr(
          'Offer sent. Waiting for the client to confirm.', 'العرض اتبعت. مستنيين العميلة تأكد.')),
      (BookingStatus.offered, false) => (Icons.bolt, context.tr(
          'You have an offer! Confirm with a deposit or suggest another price.',
          'جالك عرض! أكدي بالعربون أو اقترحي سعر تاني.')),
      (BookingStatus.countered, true) => (Icons.bolt, context.tr(
          'The client suggested ${egp(b.clientCounter ?? 0)}. Accept it or send a new price.',
          'العميلة اقترحت ${egp(b.clientCounter ?? 0)}. وافقي أو ابعتي سعر جديد.')),
      (BookingStatus.countered, false) => (Icons.hourglass_top, context.tr(
          'Counter-offer sent. Waiting for ${b.artistName}.', 'العرض المضاد اتبعت. مستنيين ${b.artistName}.')),
      (BookingStatus.confirmed, true) => (Icons.event_available, context.tr(
          'Confirmed! On the day, tap "I\'m on my way", then scan the client\'s QR code.',
          'اتأكد! يوم المناسبة دوسي "أنا في الطريق" وبعدين اعملي سكان للـ QR.')),
      (BookingStatus.confirmed, false) => (Icons.event_available, context.tr(
          'Confirmed! Show your QR code to the artist when she arrives.',
          'اتأكد! ورّي الـ QR للأرتست لما توصل.')),
      (BookingStatus.onTheWay, true) => (Icons.qr_code_scanner, context.tr(
          'Scan the client\'s QR code when you arrive.', 'اعملي سكان للـ QR بتاع العميلة لما توصلي.')),
      (BookingStatus.onTheWay, false) => (Icons.directions_car, context.tr(
          '${b.artistName} is on the way. Have your QR code ready.', '${b.artistName} في الطريق. جهّزي الـ QR.')),
      (BookingStatus.arrived, true) => (Icons.brush, context.tr(
          'Checked in. Mark the booking complete when you finish.', 'اتعمل check-in. خلّصي الحجز لما تخلصي.')),
      (BookingStatus.arrived, false) => (Icons.brush, context.tr(
          'Your glam session is on. Enjoy! 💕', 'الجلسة بدأت. استمتعي! 💕')),
      (BookingStatus.completed, true) => (Icons.celebration, b.reviewed
          ? context.tr('Done – the client left a review.', 'خلص – العميلة قيّمتك.')
          : context.tr('Done! Deposit released to you.', 'خلص! العربون وصلك.')),
      (BookingStatus.completed, false) => (Icons.star_outline, b.reviewed
          ? context.tr('Thanks for your review!', 'شكراً على تقييمك!')
          : context.tr('How was it? Leave a review with photos.', 'كانت إزاي؟ قيّمي وضيفي صور.')),
      (BookingStatus.declined, _) =>
        (Icons.block, context.tr('The artist declined this request.', 'الأرتست اعتذرت عن الطلب.')),
      (BookingStatus.cancelled, _) =>
        (Icons.cancel_outlined, context.tr('This booking was cancelled.', 'الحجز اتلغى.')),
    };
    final c = statusColor(b.status);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: Container(
        key: ValueKey('${b.status}-${b.reviewed}'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Icon(icon, color: c),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      ),
    );
  }
}

class _EtaCard extends StatelessWidget {
  const _EtaCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final at = booking.arrivesAt;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.directions_car_filled, color: ZColors.rose),
          title: Text(at == null
              ? context.tr('On the way', 'في الطريق')
              : context.tr('Arriving around ${fmtTime(context, at)}', 'هتوصل حوالي ${fmtTime(context, at)}')),
          subtitle: booking.etaMinutes == null
              ? null
              : Text(context.tr('About ${booking.etaMinutes} min by car', 'حوالي ${booking.etaMinutes} دقيقة بالعربية')),
        ),
      ),
    );
  }
}

class _QrCard extends StatefulWidget {
  const _QrCard({required this.booking});
  final Booking booking;

  @override
  State<_QrCard> createState() => _QrCardState();
}

class _QrCardState extends State<_QrCard> {
  // The secret lives on the client-only occasion doc.
  late Future<String?> _secret = BookingRepo.qrSecret(widget.booking);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Text(context.tr('Your check-in code', 'كود الـ check-in'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
              context.tr('The artist scans this when she arrives. It proves the visit and releases her deposit.',
                  'الأرتست بتعمل سكان للكود ده لما توصل. ده بيثبت الزيارة وبيوصلها العربون.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
            ),
            const SizedBox(height: 12),
            FutureBuilder<String?>(
              future: _secret,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Skeleton(height: 216, width: 216);
                }
                final code = snap.data;
                if (snap.hasError || code == null) {
                  return TextButton.icon(
                    onPressed: () => setState(() => _secret = BookingRepo.qrSecret(widget.booking)),
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr('Could not load the code – retry', 'مقدرناش نجيب الكود – حاولي تاني')),
                  );
                }
                return Column(children: [
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(8),
                    child: QrImageView(data: code, size: 200, backgroundColor: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(code.split(':').last,
                      style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w700)),
                ]);
              },
            ),
          ]),
        ),
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('Price', 'السعر'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              if (b.estimateMax > 0)
                _KV(context.tr('Menu estimate', 'التقدير من الأسعار'), PriceRange(b.estimateMin, b.estimateMax).format()),
              if (b.offers.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final o in b.offers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Icon(o.by == 'artist' ? Icons.brush_outlined : Icons.person_outline,
                          size: 16, color: t.hintColor),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${o.by == 'artist' ? context.tr('Artist offered', 'الأرتست عرضت') : context.tr('Client suggested', 'العميلة اقترحت')}'
                          '${(o.note ?? '').isEmpty ? '' : ' – "${o.note}"'}',
                          style: TextStyle(color: t.hintColor, fontSize: 13),
                        ),
                      ),
                      Text(egp(o.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
                const Divider(),
              ],
              if (b.price != null) _KV(context.tr('Services', 'الخدمات'), egp(b.price!)),
              _KV(
                context.tr('Travel fee', 'المواصلات'),
                '${egp(b.travelFee)}${b.distanceKm == null ? '' : ' · ${b.distanceKm} km'}',
              ),
              if (b.price != null) ...[
                const Divider(),
                _KV(context.tr('Total', 'الإجمالي'), egp(b.total), bold: true),
                _KV(
                  context.tr('Deposit (${(AppConst.depositRate * 100).round()}%)', 'العربون (${(AppConst.depositRate * 100).round()}%)'),
                  b.depositPaid
                      ? '${egp(b.depositAmount)} ✓ ${b.depositReleased ? context.tr('released', 'اتحوّل') : context.tr('held', 'محجوز')}'
                      : egp(Pricing.deposit(b.total)),
                ),
                if (b.depositPaid)
                  _KV(context.tr('Pay the artist on the day', 'الباقي يوم المناسبة'), egp(b.total - b.depositAmount)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _KV extends StatelessWidget {
  const _KV(this.k, this.v, {this.bold = false});
  final String k;
  final String v;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: TextStyle(fontWeight: bold ? FontWeight.w800 : null))),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 17 : null)),
        ]),
      );
}

/// Smart booking brief (AI). The artist can (re)generate it.
class _BriefCard extends StatefulWidget {
  const _BriefCard({required this.booking, required this.asArtist});
  final Booking booking;
  final bool asArtist;

  @override
  State<_BriefCard> createState() => _BriefCardState();
}

class _BriefCardState extends State<_BriefCard> {
  bool _busy = false;

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final doc = await Db.artists.doc(widget.booking.artistId).get();
      await BookingRepo.regenerateBrief(widget.booking, ArtistProfile.fromDoc(doc));
    } catch (e) {
      if (mounted) {
        showSnack(context, context.trRead('AI brief failed. Try again later.', 'الملخص فشل. جربي تاني بعدين.'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brief = widget.booking.brief;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        color: ZColors.gold.withValues(alpha: 0.07),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.auto_awesome, color: ZColors.gold, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(context.tr('AI booking brief', 'ملخص الحجز بالذكاء الاصطناعي'),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                if (widget.asArtist)
                  _busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : IconButton(
                          tooltip: context.tr('Regenerate', 'اعملي ملخص جديد'),
                          icon: const Icon(Icons.refresh),
                          onPressed: _generate,
                        ),
              ]),
              const SizedBox(height: 6),
              if ((brief ?? '').isEmpty)
                Text(context.tr('No brief yet – tap ↻ to create one.', 'مفيش ملخص لسه – دوسي ↻.'),
                    style: TextStyle(color: Theme.of(context).hintColor))
              else
                Text(brief!, style: const TextStyle(height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeopleCard extends StatelessWidget {
  const _PeopleCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final ar = context.isAr;
    final people = [...booking.people]..sort((a, b) => a.time.compareTo(b.time));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${context.tr('People', 'الأشخاص')} (${people.length})'
                '${booking.workMinutes > 0 ? ' · ${booking.workMinutes} ${context.tr('min', 'دقيقة')}' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              for (final p in people)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text(p.time.isEmpty ? '?' : p.time, style: const TextStyle(fontSize: 11))),
                  title: Text('${p.name} · ${PersonRole.byId(p.roleId).label(ar)}'),
                  subtitle: Text(p.serviceIds.map((id) => ServiceTemplate.byId(id)?.label(ar) ?? id).join(', ')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LookCard extends StatelessWidget {
  const _LookCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('The look', 'اللوك'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (b.referencePhotoUrl != null)
                  GestureDetector(
                    onTap: () => openPhoto(context, b.referencePhotoUrl!),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(b.referencePhotoUrl!, width: 96, height: 120, fit: BoxFit.cover),
                    ),
                  ),
                if (b.referencePhotoUrl != null) const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final tag in b.styleTags) TagPill(tag, highlight: true),
                      ]),
                      if (b.notes.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(b.notes),
                      ],
                    ],
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Venue on an OpenStreetMap map (flutter_map, no API key).
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final loc = booking.location;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (loc.hasCoords)
            SizedBox(
              height: 170,
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: LatLng(loc.lat!, loc.lng!),
                  initialZoom: 14,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.zaffa.zaffa',
                  ),
                  MarkerLayer(markers: [
                    Marker(
                      point: LatLng(loc.lat!, loc.lng!),
                      width: 44,
                      height: 44,
                      alignment: Alignment.topCenter,
                      child: const Icon(Icons.location_on, color: ZColors.rose, size: 44),
                    ),
                  ]),
                ],
              ),
            ),
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(loc.address.isEmpty ? '—' : loc.address),
            trailing: IconButton(
              tooltip: context.tr('Copy address', 'انسخي العنوان'),
              icon: const Icon(Icons.copy),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: loc.address));
                showSnack(context, context.trRead('Address copied', 'العنوان اتنسخ'));
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- actions

class _Actions extends StatefulWidget {
  const _Actions({required this.booking, required this.asArtist});
  final Booking booking;
  final bool asArtist;

  @override
  State<_Actions> createState() => _ActionsState();
}

class _ActionsState extends State<_Actions> {
  bool _busy = false;
  Booking get b => widget.booking;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted && done != null) showSnack(context, done);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------- artist
  Future<void> _offer({double? amount}) async {
    final ({double amount, String? note})? value = amount != null
        ? (amount: amount, note: null)
        : await priceDialog(
            context,
            title: context.trRead('Your price', 'سعرك'),
            help: context.trRead(
                'For all services, without the ${egp(b.travelFee)} travel fee.',
                'لكل الخدمات، من غير مواصلات ${egp(b.travelFee)}.'),
            initial: b.clientCounter ?? b.price ?? PriceRange(b.estimateMin, b.estimateMax).mid,
          );
    if (value == null || !mounted) return;
    await _run(() => BookingRepo.offer(b, value.amount, note: value.note),
        done: context.trRead('Offer sent ✨', 'العرض اتبعت ✨'));
  }

  Future<void> _decline() async {
    final ok = await confirmDialog(
      context,
      title: context.trRead('Decline this request?', 'تعتذري عن الطلب؟'),
      yes: context.trRead('Decline', 'اعتذري'),
      danger: true,
    );
    if (ok) await _run(() => BookingRepo.decline(b));
  }

  Future<void> _onTheWay() async {
    await _run(() async {
      RouteInfo? route;
      final loc = b.location;
      if (loc.hasCoords) {
        try {
          final me = await LocationService.current();
          route = await RouteService.drive(me.latitude, me.longitude, loc.lat!, loc.lng!);
        } catch (_) {
          // no GPS: still mark as on the way, just without an ETA
        }
      }
      await BookingRepo.onTheWay(b, route: route);
    }, done: context.trRead('The client was notified 🚗', 'العميلة اتبلغت 🚗'));
  }

  Future<void> _complete() async {
    final ok = await confirmDialog(
      context,
      title: context.trRead('Mark as completed?', 'تخلصي الحجز؟'),
      message: context.trRead('The deposit of ${egp(b.depositAmount)} will be released to you.',
          'العربون ${egp(b.depositAmount)} هيتحوّل ليكي.'),
      yes: context.trRead('Complete', 'خلصت'),
    );
    if (ok && mounted) {
      await _run(() => BookingRepo.complete(b), done: context.trRead('Great job! 🎉', 'برافو! 🎉'));
    }
  }

  // ------------------------------------------------------------- client
  Future<void> _confirm() async {
    final last4 = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PaymentSheet(amount: Pricing.deposit(b.total), total: b.total),
    );
    if (last4 == null || !mounted) return;
    await _run(() => BookingRepo.confirm(b, cardLast4: last4),
        done: context.trRead('Booked! 🎉 Your QR code is ready.', 'اتحجز! 🎉 الـ QR جاهز.'));
  }

  Future<void> _counter() async {
    final value = await priceDialog(
      context,
      title: context.trRead('Suggest a price', 'اقترحي سعر'),
      help: context.trRead('For all services, without the travel fee.', 'لكل الخدمات، من غير المواصلات.'),
      initial: ((b.price ?? 0) * 0.9).roundToDouble(),
      max: b.price,
    );
    if (value == null || !mounted) return;
    await _run(() => BookingRepo.counter(b, value.amount, note: value.note),
        done: context.trRead('Counter-offer sent', 'العرض المضاد اتبعت'));
  }

  Future<void> _cancel() async {
    final ok = await confirmDialog(
      context,
      title: context.trRead('Cancel this booking?', 'تلغي الحجز؟'),
      message: b.depositPaid
          ? context.trRead('Your ${egp(b.depositAmount)} deposit will be refunded (simulated).',
              'العربون ${egp(b.depositAmount)} هيرجعلك (محاكاة).')
          : null,
      yes: context.trRead('Cancel booking', 'الغي الحجز'),
      danger: true,
    );
    if (ok) await _run(() => BookingRepo.cancel(b));
  }

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[];
    void primary(String label, IconData icon, VoidCallback onTap) => buttons.add(Expanded(
          flex: 2,
          child: FilledButton.icon(onPressed: _busy ? null : onTap, icon: Icon(icon), label: Text(label)),
        ));
    void secondary(String label, VoidCallback onTap, {bool danger = false}) => buttons.add(Expanded(
          child: OutlinedButton(
            style: danger ? OutlinedButton.styleFrom(foregroundColor: ZColors.danger) : null,
            onPressed: _busy ? null : onTap,
            child: Text(label, textAlign: TextAlign.center),
          ),
        ));

    if (widget.asArtist) {
      switch (b.status) {
        case BookingStatus.requested:
          secondary(context.tr('Decline', 'اعتذري'), _decline, danger: true);
          primary(context.tr('Send price', 'ابعتي السعر'), Icons.send, _offer);
        case BookingStatus.countered:
          secondary(context.tr('New price', 'سعر جديد'), _offer);
          primary(context.tr('Accept ${egp(b.clientCounter ?? 0)}', 'وافقي ${egp(b.clientCounter ?? 0)}'),
              Icons.check, () => _offer(amount: b.clientCounter));
        case BookingStatus.confirmed:
          primary(context.tr('I\'m on my way', 'أنا في الطريق'), Icons.directions_car, _onTheWay);
        case BookingStatus.onTheWay:
          primary(context.tr('Scan client\'s QR', 'سكان للـ QR'), Icons.qr_code_scanner,
              () => context.push('/booking/${b.id}/scan'));
        case BookingStatus.arrived:
          primary(context.tr('Mark completed', 'خلصت'), Icons.celebration, _complete);
        default:
          break;
      }
    } else {
      switch (b.status) {
        case BookingStatus.offered:
          secondary(context.tr('Counter', 'سعر تاني'), _counter);
          primary(context.tr('Confirm & pay deposit', 'أكدي وادفعي العربون'), Icons.lock_outline, _confirm);
        case BookingStatus.requested:
        case BookingStatus.countered:
        case BookingStatus.confirmed:
          secondary(context.tr('Cancel booking', 'الغي الحجز'), _cancel, danger: true);
        case BookingStatus.completed when !b.reviewed:
          primary(context.tr('Rate & review', 'قيّمي'), Icons.star_outline,
              () => context.push('/booking/${b.id}/review'));
        default:
          break;
      }
    }
    if (buttons.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            buttons[i],
          ],
          if (_busy) ...[
            const SizedBox(width: 10),
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------- dialogs & sheets

/// Price + optional note. Validates a positive whole number.
Future<({double amount, String? note})?> priceDialog(
  BuildContext context, {
  required String title,
  required String help,
  required double initial,
  double? max,
}) {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(text: initial > 0 ? initial.toStringAsFixed(0) : '');
  final note = TextEditingController();
  return showDialog<({double amount, String? note})>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(suffixText: 'EGP', helperText: help, helperMaxLines: 2),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                if (n == null || n < 100) return ctx.trRead('Enter at least 100', 'اكتبي ١٠٠ على الأقل');
                if (n > 200000) return ctx.trRead('That looks too high', 'الرقم كبير أوي');
                if (max != null && n >= max) {
                  return ctx.trRead('Must be lower than the offer', 'لازم يكون أقل من العرض');
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: note,
              maxLength: 100,
              decoration: InputDecoration(labelText: ctx.trRead('Note (optional)', 'ملاحظة (اختياري)')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.trRead('Back', 'رجوع'))),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            Navigator.pop(ctx, (
              amount: double.parse(amount.text),
              note: note.text.trim().isEmpty ? null : note.text.trim(),
            ));
          },
          child: Text(ctx.trRead('Send', 'ابعتي')),
        ),
      ],
    ),
  );
}

/// Simulated card payment for the deposit. Validates the card number
/// (Luhn), expiry and CVV; nothing is charged. Returns the last 4 digits.
class PaymentSheet extends StatefulWidget {
  const PaymentSheet({super.key, required this.amount, required this.total});
  final double amount;
  final double total;

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  bool _paying = false;

  @override
  void dispose() {
    _number.dispose();
    _expiry.dispose();
    _cvv.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _paying = true);
    await Future<void>.delayed(const Duration(milliseconds: 1200)); // "processing"
    if (!mounted) return;
    final digits = _number.text.replaceAll(' ', '');
    Navigator.pop(context, digits.substring(digits.length - 4));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text(context.tr('Pay deposit', 'ادفعي العربون'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
              const SizedBox(height: 4),
              Text(
                context.tr(
                    '${egp(widget.amount)} now, ${egp(widget.total - widget.amount)} to the artist on the day. '
                        'Held by Zaffa until the artist checks in.',
                    '${egp(widget.amount)} دلوقتي، و${egp(widget.total - widget.amount)} للأرتست يوم المناسبة. '
                        'زفّة بتحتفظ بيه لحد ما الأرتست تعمل check-in.'),
                style: TextStyle(color: t.hintColor),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _number,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, _CardNumberFormatter()],
                decoration: InputDecoration(
                  labelText: context.tr('Card number', 'رقم الكارت'),
                  prefixIcon: const Icon(Icons.credit_card),
                  helperText: context.tr('Test card: 4242 4242 4242 4242', 'كارت تجربة: 4242 4242 4242 4242'),
                ),
                validator: (v) => luhnValid((v ?? '').replaceAll(' ', ''))
                    ? null
                    : context.trRead('Invalid card number', 'رقم الكارت غلط'),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _expiry,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, _ExpiryFormatter()],
                    decoration: const InputDecoration(labelText: 'MM/YY'),
                    validator: (v) => expiryValid(v ?? '', DateTime.now())
                        ? null
                        : context.trRead('Invalid / expired', 'غلط أو منتهي'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _cvv,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    decoration: const InputDecoration(labelText: 'CVV'),
                    validator: (v) => RegExp(r'^\d{3,4}$').hasMatch(v ?? '')
                        ? null
                        : context.trRead('3–4 digits', '٣–٤ أرقام'),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.info_outline, size: 16, color: t.hintColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(context.tr('Demo payment – no money is charged.', 'دفع تجريبي – مفيش فلوس بتتخصم.'),
                      style: TextStyle(color: t.hintColor, fontSize: 12)),
                ),
              ]),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _paying ? null : _pay,
                icon: _paying
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.lock_outline),
                label: Text(_paying
                    ? context.tr('Processing…', 'جاري الدفع…')
                    : context.tr('Pay ${egp(widget.amount)}', 'ادفعي ${egp(widget.amount)}')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(' ', '');
    final capped = digits.length > 19 ? digits.substring(0, 19) : digits;
    final out = StringBuffer();
    for (var i = 0; i < capped.length; i++) {
      if (i > 0 && i % 4 == 0) out.write(' ');
      out.write(capped[i]);
    }
    final s = out.toString();
    return TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var d = newValue.text.replaceAll('/', '');
    if (d.length > 4) d = d.substring(0, 4);
    final s = d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}
