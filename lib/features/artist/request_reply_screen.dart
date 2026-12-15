// lib/features/artist/request_reply_screen.dart
//
// Artist · New request (design 07, Part 4 P4-02). Opened from the Requests
// tab. Shows the client, the booking brief, who is getting ready, and a
// price stepper. The artist can:
//   • send an offer (requested → offered)
//   • accept the client's counter (countered → offered at the client's price)
//   • send a new counter-offer (countered → offered at her price)
//   • decline (→ declined, optional reason)
// Prices here are TOTALS (travel included), like the client sees them.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/booking.dart';
import '../../repositories/artist_repository.dart';
import '../../repositories/booking_repository.dart';
import '../booking/booking_sheets.dart';
import '../booking/booking_widgets.dart';
import '../client/artist_widgets.dart';
import 'artist_requests_screen.dart' show needsReply;

/// Hours the artist has to answer (shown as a hint, not enforced).
const int kReplyWindowHours = 24;

/// Price the stepper starts at: the client's counter, or the middle of the
/// estimate (+ travel) rounded to 100.
double startingPrice(Booking b) {
  if (b.status == BookingStatus.countered && (b.clientCounter ?? 0) > 0) return b.clientCounter!;
  final mid = b.estimateMax > 0 ? (b.estimateMin + b.estimateMax) / 2 : 1000;
  return ((mid + b.travelFee) / 100).round() * 100.0;
}

class RequestReplyScreen extends StatefulWidget {
  const RequestReplyScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<RequestReplyScreen> createState() => _RequestReplyScreenState();
}

class _RequestReplyScreenState extends State<RequestReplyScreen> {
  late Stream<LiveData<Booking?>> _stream;
  double? _price;
  bool _busy = false;
  bool _done = false; // answered: keep this view while the page closes

  @override
  void initState() {
    super.initState();
    _stream = BookingRepository.watchBooking(widget.bookingId).asLive();
  }

  void _retry() => setState(() => _stream = BookingRepository.watchBooking(widget.bookingId).asLive());

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      _done = true;
      showSnack(context, done);
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(Booking b, double total, {String? note}) => _run(
        () => BookingRepository.sendOffer(b, total, note: note),
        b.status == BookingStatus.countered && total == b.clientCounter
            ? context.trRead('Accepted — ${b.clientName} can now pay the deposit',
                'اتقبل — ${b.clientName} تقدر تدفع العربون دلوقتي')
            : context.trRead('Offer of ${egp(total)} sent to ${b.clientName}',
                'عرض ${egp(total)} اتبعت لـ ${b.clientName}'),
      );

  Future<void> _typePrice(Booking b) async {
    final r = await showAmountSheet(
      context,
      title: context.trRead('Your price', 'سعرك'),
      subtitle: context.trRead(
        'Total for the client, travel included (${egp(b.travelFee)}). You can add a short note.',
        'الإجمالي للعميلة شامل الانتقال (${egp(b.travelFee)}). ممكن تكتبي ملاحظة.',
      ),
      action: context.trRead('Send offer', 'ابعتي العرض'),
      initial: _price,
    );
    if (r == null || !mounted) return;
    setState(() => _price = r.amount);
    await _send(b, r.amount, note: r.note);
  }

  Future<void> _decline(Booking b) async {
    final reason = await askReason(
      context,
      title: context.trRead('Decline this request?', 'ترفضي الطلب؟'),
      message: context.trRead('${b.clientName} will be notified.', '${b.clientName} هيوصلها إشعار.'),
      confirm: context.trRead('Decline', 'ارفضي'),
    );
    if (reason == null || !mounted) return;
    await _run(() => BookingRepository.decline(b, reason: reason), context.trRead('Request declined', 'الطلب اترفض'));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<LiveData<Booking?>>(
      stream: _stream,
      initialData: const LiveData.loading(),
      builder: (context, snap) {
        final live = snap.data ?? const LiveData<Booking?>.loading();
        if (snap.hasError || live.status == LiveStatus.failed) {
          return Scaffold(appBar: AppBar(), body: ErrorState(error: snap.error ?? live.error ?? '', onRetry: _retry));
        }
        if (live.status == LiveStatus.loading) {
          return Scaffold(appBar: AppBar(), body: const SkeletonList(count: 3, itemHeight: 140));
        }
        final b = live.data;
        if (b == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.search_off_rounded,
              title: context.tr('Request not found', 'الطلب مش موجود'),
              message: context.tr('It may have been removed.', 'ممكن يكون اتمسح.'),
            ),
          );
        }
        if (!needsReply(b) && !_busy && !_done) {
          // Answered already, or the client cancelled meanwhile.
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.mark_email_read_outlined,
              title: context.tr('Nothing to answer', 'مفيش حاجة تردي عليها'),
              message: context.tr('This request is now: ${b.status.value.replaceAll('_', ' ')}.',
                  'الطلب حالته دلوقتي: ${b.status.value.replaceAll('_', ' ')}.'),
              action: FilledButton(
                onPressed: () => context.pushReplacement('/booking/${b.id}'),
                child: Text(context.tr('Open booking', 'افتحي الحجز')),
              ),
            ),
          );
        }
        _price ??= startingPrice(b);
        return _buildReply(context, b);
      },
    );
  }

  Widget _buildReply(BuildContext context, Booking b) {
    final countered = b.status == BookingStatus.countered;
    final price = _price!;
    final minPrice = b.travelFee + 100;
    final acceptsCounter = countered && price == b.clientCounter;
    final cta = acceptsCounter
        ? context.tr('Accept ${egp(price)}', 'اقبلي ${egp(price)}')
        : countered
            ? context.tr('Send counter-offer', 'ابعتي عرض جديد')
            : context.tr('Send offer', 'ابعتي العرض');

    return Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    _Header(booking: b),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (countered) ...[
                            _CounterNote(booking: b),
                            const SizedBox(height: 12),
                          ],
                          _BriefCard(booking: b),
                          const SizedBox(height: 12),
                          _PriceCard(
                            booking: b,
                            price: price,
                            onMinus: _busy || price - 100 < minPrice ? null : () => setState(() => _price = price - 100),
                            onPlus: _busy ? null : () => setState(() => _price = price + 100),
                            onType: _busy ? null : () => _typePrice(b),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : () => _decline(b),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                            side: BorderSide(color: ZColors.lineStrong),
                            foregroundColor: ZColors.ink,
                          ),
                          child: Text(context.tr('Decline', 'ارفضي')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: _busy ? null : () => _send(b, price),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                            backgroundColor: ZColors.rosewood,
                          ),
                          child: _busy
                              ? const SizedBox(
                                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                              : Text(cta),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ header
class _Header extends StatelessWidget {
  const _Header({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final countered = b.status == BookingStatus.countered;
    final occasion = OccasionType.byId(b.occasionType).label(context.isAr);
    final since = b.statusTimes[b.status.value] ?? b.createdAt;
    final left = since == null ? null : since.add(const Duration(hours: kReplyWindowHours)).difference(DateTime.now());
    final area = areaOf(b.location.address);
    const soft = Color(0xFFDCCFDD);

    return Container(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 14, 20, 18),
      decoration: const BoxDecoration(
        color: ZColors.aubergine,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _RoundButton(
                icon: Icons.arrow_back_ios_new_rounded,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onTap: () => context.canPop() ? context.pop() : context.go('/artist/requests'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      countered ? context.tr('Counter-offer', 'عرض مقابل') : context.tr('New request', 'طلب جديد'),
                      style: ZType.display(size: 26, color: Colors.white),
                    ),
                    Text(context.tr('Gahza for Artists · ${b.artistName}', 'جهزة للأرتستات · ${b.artistName}'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: ZType.ui(size: 12, color: soft)),
                  ],
                ),
              ),
              if (left != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: ZColors.pinkLight.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.schedule_rounded, size: 14, color: ZColors.pinkLight),
                      const SizedBox(width: 5),
                      Text(
                        left.isNegative
                            ? context.tr('Reply soon', 'ردي بسرعة')
                            : left.inHours >= 1
                                ? context.tr('${left.inHours} h left', 'باقي ${left.inHours} ساعة')
                                : context.tr('${left.inMinutes} min left', 'باقي ${left.inMinutes} دقيقة'),
                        style: ZType.ui(size: 11.5, weight: FontWeight.w700, color: ZColors.pinkLight),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                _ClientAvatar(url: b.clientPhotoUrl, name: b.clientName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${b.clientName} · $occasion',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ZType.ui(size: 14, weight: FontWeight.w700, color: Colors.white)),
                      Text(
                        [bookingWhen(context, b), if (area.isNotEmpty) area].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ZType.ui(size: 12, color: soft),
                      ),
                    ],
                  ),
                ),
                _RoundButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  tooltip: context.tr('Message ${b.clientName}', 'كلمي ${b.clientName}'),
                  onTap: () => context.push('/chat/${b.id}'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.white.withValues(alpha: 0.13),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 19, color: Colors.white)),
          ),
        ),
      );
}

/// Blush circle with the client's initial (design 07), or her photo.
class _ClientAvatar extends StatelessWidget {
  const _ClientAvatar({required this.url, required this.name});
  final String? url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final letter = Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: ZColors.blush, shape: BoxShape.circle),
      child: Text(initialsOf(name).substring(0, 1),
          style: ZType.display(size: 21, color: ZColors.blushText)),
    );
    if (url == null || url!.isEmpty) return letter;
    return ClipOval(
      child: SizedBox(width: 44, height: 44, child: netImage(url!, fit: BoxFit.cover, fallback: letter)),
    );
  }
}

// ------------------------------------------------------------- counter note
class _CounterNote extends StatelessWidget {
  const _CounterNote({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final clientOffers = b.offers.where((o) => o.by == 'client').toList();
    final note = clientOffers.isEmpty ? null : clientOffers.last.note;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: ZColors.blush, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('${b.clientName} suggests ${egp(b.clientCounter ?? 0)}', '${b.clientName} بتقترح ${egp(b.clientCounter ?? 0)}'),
            style: ZType.ui(size: 14, weight: FontWeight.w700, color: ZColors.blushText),
          ),
          const SizedBox(height: 2),
          Text(
            context.tr('Your last offer was ${egp(b.total)}. Accept it, or send a new price.',
                'عرضك الأخير كان ${egp(b.total)}. اقبليه أو ابعتي سعر جديد.'),
            style: ZType.ui(size: 12.5, color: ZColors.blushText),
          ),
          if (note != null && note.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('“${note.trim()}”', style: ZType.ui(size: 13, color: ZColors.blushText).copyWith(fontStyle: FontStyle.italic)),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- brief card
class _BriefCard extends StatefulWidget {
  const _BriefCard({required this.booking});
  final Booking booking;

  @override
  State<_BriefCard> createState() => _BriefCardState();
}

class _BriefCardState extends State<_BriefCard> {
  // Created once, so pressing +/− doesn't re-subscribe.
  late final Stream<ArtistProfile?> _artist = ArtistRepository.watchArtist(widget.booking.artistId);

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final arabic = context.isAr;
    final brief = (b.brief ?? '').trim().isNotEmpty
        ? b.brief!.trim()
        : b.notes.trim().isNotEmpty
            ? b.notes.trim()
            : context.tr('No notes from the client.', 'مفيش ملاحظات من العميلة.');

    // Service names and on-site time come from the artist's own services.
    return StreamBuilder<ArtistProfile?>(
      stream: _artist,
      builder: (context, snap) {
        final services = {for (final s in snap.data?.services ?? const <ArtistService>[]) s.id: s};
        String serviceName(String id) =>
            services[id]?.name ?? ServiceTemplate.byId(id)?.label(arabic) ?? id.replaceAll('_', ' ');
        final minutes = b.people.fold<int>(
            0, (sum, p) => sum + p.serviceIds.fold<int>(0, (s, id) => s + (services[id]?.minutes ?? 0)));

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ZColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ZColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, size: 14, color: ZColors.rosewoodDark),
                  const SizedBox(width: 6),
                  Text(
                    ((b.brief ?? '').trim().isNotEmpty
                            ? context.tr('AI booking brief', 'ملخص الحجز بالذكاء الاصطناعي')
                            : context.tr('Booking brief', 'ملخص الحجز'))
                        .toUpperCase(),
                    style: ZType.ui(size: 11, weight: FontWeight.w700, color: ZColors.rosewoodDark)
                        .copyWith(letterSpacing: 1.2),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (b.referencePhotoUrl != null) ...[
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
                        child: SizedBox(
                          width: 74,
                          height: 92,
                          child: Semantics(
                            label: context.tr("Client's reference look", 'اللوك اللي العميلة عايزاه'),
                            child: netImage(b.referencePhotoUrl!, fit: BoxFit.cover),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(brief, style: ZType.ui(size: 13.5, weight: FontWeight.w700).copyWith(height: 1.35)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 5,
                          runSpacing: 5,
                          children: [
                            _Chip(
                              context.tr('${b.people.length} ${b.people.length == 1 ? 'person' : 'people'}',
                                  '${b.people.length} أشخاص'),
                              bg: ZColors.blush,
                              fg: ZColors.blushText,
                            ),
                            if (minutes > 0)
                              _Chip(
                                context.tr('~${_duration(minutes)} on site', '~${_duration(minutes)} شغل'),
                                bg: const Color(0xFFF3EEE6),
                                fg: const Color(0xFF5A4A2E),
                              ),
                            _Chip(
                              b.place == 'venue' ? context.tr('At the venue', 'في القاعة') : context.tr('At home', 'في البيت'),
                              bg: const Color(0xFFF3EEE6),
                              fg: const Color(0xFF5A4A2E),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0xFFF1EAE8)),
              const SizedBox(height: 4),
              for (final p in b.people)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: p.name.trim().isEmpty ? PersonRole.byId(p.roleId).label(arabic) : p.name.trim(),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(text: ' · ${p.serviceIds.map(serviceName).join(' + ')}'),
                          ]),
                          style: ZType.ui(size: 13),
                        ),
                      ),
                      Text(_time(context, p.time), style: ZType.ui(size: 13, color: ZColors.muted)),
                    ],
                  ),
                ),
              if (b.location.address.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.place_outlined, size: 15, color: ZColors.muted),
                    const SizedBox(width: 6),
                    Expanded(child: Text(b.location.address, style: ZType.ui(size: 12.5, color: ZColors.muted))),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  static String _duration(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    if (appIsArabic) {
      if (h == 0) return localDigits('$m دقيقة');
      return localDigits(m == 0 ? '$h ساعة' : '$h ساعة و$m دقيقة');
    }
    if (h == 0) return '$m m';
    return m == 0 ? '$h h' : '$h h $m m';
  }

  static String _time(BuildContext context, String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first);
    final m = parts.length > 1 ? int.tryParse(parts[1]) : null;
    return h == null || m == null ? '—' : TimeOfDay(hour: h, minute: m).formatL(context);
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {required this.bg, required this.fg});
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: ZType.ui(size: 11, weight: FontWeight.w600, color: fg)),
      );
}

// ---------------------------------------------------------------- price card
class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.booking,
    required this.price,
    required this.onMinus,
    required this.onPlus,
    required this.onType,
  });

  final Booking booking;
  final double price;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final VoidCallback? onType;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final hasEstimate = b.estimateMax > 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ZColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ZColors.line),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(context.tr('Your price', 'سعرك'), style: ZType.ui(size: 14, weight: FontWeight.w700)),
              const Spacer(),
              if (hasEstimate)
                Flexible(
                  child: Text(
                    context.tr(
                      'Suggested ${egpRange(b.estimateMin + b.travelFee, b.estimateMax + b.travelFee)}',
                      'المقترح ${egpRange(b.estimateMin + b.travelFee, b.estimateMax + b.travelFee)}',
                    ),
                    textAlign: TextAlign.end,
                    style: ZType.ui(size: 12, color: ZColors.muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _StepButton(icon: Icons.remove_rounded, tooltip: context.tr('Lower price by 100', 'قللي 100'), onTap: onMinus),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onType,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        FittedBox(child: Text(egp(price), style: ZType.display(size: 34))),
                        Text(
                          b.travelFee > 0
                              ? context.tr('incl. ${egp(b.travelFee)} travel · tap to type', 'شامل ${egp(b.travelFee)} انتقال · دوسي للكتابة')
                              : context.tr('tap to type an exact price', 'دوسي واكتبي السعر'),
                          style: ZType.ui(size: 11.5, color: ZColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _StepButton(icon: Icons.add_rounded, tooltip: context.tr('Raise price by 100', 'زودي 100'), onTap: onPlus),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'The client pays a ${(AppConst.depositRate * 100).round()}% deposit (${egp(math.max(0, (price * AppConst.depositRate).round()))}) to confirm.',
              'العميلة بتدفع عربون ${(AppConst.depositRate * 100).round()}% (${egp(math.max(0, (price * AppConst.depositRate).round()))}) عشان تأكد.',
            ),
            textAlign: TextAlign.center,
            style: ZType.ui(size: 11.5, color: ZColors.muted),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: ZColors.porcelain,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: ZColors.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(icon, size: 20, color: onTap == null ? ZColors.lineStrong : ZColors.ink),
            ),
          ),
        ),
      );
}
