// lib/features/artist/artist_requests_screen.dart
//
// Artist "Requests" tab (Part 4, P4-01). Live list of everything clients
// send her, from a StreamProvider (requirement D): a new request appears
// within a second, without refreshing. Tabs: New (needs a reply), Upcoming
// (offer sent / confirmed / today), Past (completed, declined, cancelled).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';
import '../../models/booking_flow.dart';
import '../../providers/session_provider.dart';
import '../../repositories/booking_repository.dart';
import '../booking/booking_widgets.dart';
import '../chat/chats_screen.dart';
import '../client/artist_widgets.dart';

/// Requests that wait for the artist's answer.
bool needsReply(Booking b) =>
    b.status == BookingStatus.requested || b.status == BookingStatus.countered;

/// "just now", "25 min ago", "3 h ago", "2 d ago"
String timeAgo(BuildContext context, DateTime? at) {
  if (at == null) return '';
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return context.tr('just now', 'دلوقتي');
  if (d.inHours < 1) return context.tr('${d.inMinutes} min ago', 'من ${d.inMinutes} دقيقة');
  if (d.inDays < 1) return context.tr('${d.inHours} h ago', 'من ${d.inHours} ساعة');
  return context.tr('${d.inDays} d ago', 'من ${d.inDays} يوم');
}

class ArtistRequestsScreen extends StatefulWidget {
  const ArtistRequestsScreen({super.key});

  @override
  State<ArtistRequestsScreen> createState() => _ArtistRequestsScreenState();
}

class _ArtistRequestsScreenState extends State<ArtistRequestsScreen> {
  int _attempt = 0;
  int _tab = 0; // 0 new, 1 upcoming, 2 past

  @override
  Widget build(BuildContext context) {
    final uid = context.select<SessionProvider, String?>((s) => s.uid) ?? '';
    return StreamProvider<LiveData<List<Booking>>>(
      key: ValueKey('$uid#$_attempt'),
      create: (_) => BookingRepository.watchArtistBookings(uid).asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, error) => LiveData.failed(error),
      child: Builder(builder: (context) {
        final live = context.watch<LiveData<List<Booking>>>();
        final all = live.data ?? const <Booking>[];
        final newCount = all.where(needsReply).length;
        return Scaffold(
          appBar: AppBar(
            title: Text(context.tr('Requests', 'الطلبات')),
            actions: [
              IconButton(
                tooltip: context.tr('Chats', 'الشات'),
                onPressed: () => context.push('/artist/chats'),
                icon: const ChatsBadge(child: Icon(Icons.chat_bubble_outline_rounded)),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: SegmentedTabs(
                      labels: [
                        newCount > 0 ? context.tr('New ($newCount)', 'جديد ($newCount)') : context.tr('New', 'جديد'),
                        context.tr('Upcoming', 'الجاية'),
                        context.tr('Past', 'اللي فاتت'),
                      ],
                      index: _tab,
                      onChanged: (i) => setState(() => _tab = i),
                    ),
                  ),
                  Expanded(child: _RequestList(tab: _tab, onRetry: () => setState(() => _attempt++))),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _RequestList extends StatelessWidget {
  const _RequestList({required this.tab, required this.onRetry});
  final int tab;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveData<List<Booking>>>();
    switch (live.status) {
      case LiveStatus.loading:
        return const SkeletonList();
      case LiveStatus.failed:
        return ErrorState(error: live.error ?? 'Unknown error', onRetry: onRetry);
      case LiveStatus.ready:
        final all = live.data ?? const <Booking>[];
        final List<Booking> list;
        switch (tab) {
          case 0:
            // New: oldest first, so nothing waits too long.
            list = all.where(needsReply).toList()..sort((a, b) => _sent(a).compareTo(_sent(b)));
          case 1:
            list = all.where((b) => b.status.isActive && !needsReply(b)).toList()
              ..sort((a, b) => a.date.compareTo(b.date));
          default:
            list = all.where((b) => b.status.isClosed).toList()..sort((a, b) => b.date.compareTo(a.date));
        }

        if (list.isEmpty) {
          final (IconData icon, String title, String message) = switch (tab) {
            0 => (
                Icons.inbox_outlined,
                context.tr('No new requests', 'مفيش طلبات جديدة'),
                context.tr("New requests show up here, and you'll get a notification.",
                    'الطلبات الجديدة بتظهر هنا، وهيوصلك إشعار.'),
              ),
            1 => (
                Icons.event_available_outlined,
                context.tr('Nothing upcoming', 'مفيش حاجة جاية'),
                context.tr('Offers you sent and confirmed bookings show up here.',
                    'العروض اللي بعتيها والحجوزات المتأكدة بتظهر هنا.'),
              ),
            _ => (
                Icons.history_rounded,
                context.tr('No past bookings', 'مفيش حجوزات قديمة'),
                context.tr('Completed, declined and cancelled bookings show up here.',
                    'الحجوزات اللي خلصت أو اترفضت أو اتلغت بتظهر هنا.'),
              ),
          };
          return EmptyState(icon: icon, title: title, message: message);
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _RequestCard(booking: list[i]),
        );
    }
  }

  static DateTime _sent(Booking b) =>
      b.statusTimes[BookingStatus.requested.value] ?? b.createdAt ?? b.date;
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final b = booking;
    final reply = needsReply(b);
    final occasion = OccasionType.byId(b.occasionType).label(context.isAr);
    final people = b.people.length;
    final money = b.price != null
        ? egp(b.total)
        : (b.estimateMax > 0 ? egpRange(b.estimateMin + b.travelFee, b.estimateMax + b.travelFee) : '');
    final received = timeAgo(
      context,
      b.status == BookingStatus.countered
          ? b.statusTimes[BookingStatus.countered.value]
          : (b.statusTimes[BookingStatus.requested.value] ?? b.createdAt),
    );

    return Material(
      color: t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: reply ? ZColors.rosewood : t.colorScheme.outlineVariant, width: reply ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push(reply ? '/artist/request/${b.id}' : '/booking/${b.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ArtistAvatar(url: b.clientPhotoUrl, name: b.clientName, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('${b.clientName} · $occasion',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ZType.ui(size: 14.5, weight: FontWeight.w700)),
                        ),
                        if (reply && received.isNotEmpty)
                          Text(received, style: ZType.ui(size: 11.5, weight: FontWeight.w600, color: ZColors.rosewood)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(bookingWhen(context, b), style: ZType.ui(size: 12.5, color: t.hintColor)),
                    Text(
                      [
                        context.tr('$people ${people == 1 ? 'person' : 'people'}', '$people أشخاص'),
                        if (b.location.address.isNotEmpty) b.location.address.split(',').last.trim(),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ZType.ui(size: 12.5, color: t.hintColor),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        StatusPill(status: b.status, by: BookingActor.artist),
                        const Spacer(),
                        if (money.isNotEmpty) Text(money, style: ZType.ui(size: 13, weight: FontWeight.w700)),
                      ],
                    ),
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

/// Red count on the Requests tab icon: how many requests wait for a reply.
/// Keeps one live Firestore listener for the whole time the artist is in.
class NewRequestsBadge extends StatefulWidget {
  const NewRequestsBadge({super.key, required this.child});
  final Widget child;

  @override
  State<NewRequestsBadge> createState() => _NewRequestsBadgeState();
}

class _NewRequestsBadgeState extends State<NewRequestsBadge> {
  String? _uid;
  Stream<int>? _count;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uid = context.read<SessionProvider>().uid;
    if (uid != _uid) {
      _uid = uid;
      _count = uid == null
          ? null
          : BookingRepository.watchArtistBookings(uid).map((list) => list.where(needsReply).length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: _count,
      builder: (context, snap) {
        final n = snap.data ?? 0;
        return Badge(
          isLabelVisible: n > 0,
          backgroundColor: ZColors.rosewood,
          label: Text(n > 9 ? '9+' : '$n'),
          child: widget.child,
        );
      },
    );
  }
}
