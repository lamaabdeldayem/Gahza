// lib/features/chat/chats_screen.dart
//
// Chats list (Part 4). Client: the "Chats" tab. Artist: opened from the
// chat icon on the Requests tab. One chat per booking. Built from the
// bookings stream (lastMessage / chatRead on each booking), so it is live
// and needs no extra queries. Also the unread badge used on both.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/app_user.dart';
import '../../models/booking.dart';
import '../../providers/session_provider.dart';
import '../../repositories/booking_repository.dart';
import '../client/artist_widgets.dart';
import 'chat_logic.dart';

/// The signed-in user's bookings (as client or as artist).
Stream<List<Booking>> _myBookings(String uid, UserRole? role) => role == UserRole.artist
    ? BookingRepository.watchArtistBookings(uid)
    : BookingRepository.watchClientBookings(uid);

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  Stream<List<Booking>>? _stream;
  String? _key;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.read<SessionProvider>();
    final key = '${s.uid}#${s.role}';
    if (key != _key && s.uid != null) {
      _key = key;
      _stream = _myBookings(s.uid!, s.role);
    }
  }

  void _retry() {
    final s = context.read<SessionProvider>();
    if (s.uid != null) setState(() => _stream = _myBookings(s.uid!, s.role));
  }

  @override
  Widget build(BuildContext context) {
    final uid = context.select<SessionProvider, String?>((s) => s.uid);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Chats', 'الشات'))),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: StreamBuilder<List<Booking>>(
            stream: _stream,
            builder: (context, snap) {
              if (snap.hasError) return ErrorState(error: snap.error!, onRetry: _retry);
              if (!snap.hasData) return const SkeletonList(count: 6, itemHeight: 72);
              final list = chatListOrder(snap.data!);
              if (list.isEmpty) {
                return EmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: context.tr('No chats yet', 'مفيش شات لسه'),
                  message: context.tr(
                    'Every booking has its own chat. It shows up here once there is a booking.',
                    'كل حجز ليه شات. هيظهر هنا أول ما يبقى في حجز.',
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: list.length,
                separatorBuilder: (_, _) => Divider(height: 1, indent: 82, color: ZColors.line),
                itemBuilder: (_, i) => _ChatTile(booking: list[i], uid: uid ?? ''),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.booking, required this.uid});
  final Booking booking;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final iAmClient = b.clientId == uid;
    final rawName = (iAmClient ? b.artistName : b.clientName).trim();
    final name = rawName.isEmpty ? context.tr('Booking', 'حجز') : rawName;
    final photo = iAmClient ? b.artistPhotoUrl : b.clientPhotoUrl;
    final unread = b.hasUnreadFor(uid);
    final closed = chatIsClosed(b);
    final occasion = OccasionType.byId(b.occasionType).label(context.isAr);

    final String preview;
    if (b.hasMessages) {
      final mine = b.lastMessageSenderId == uid;
      preview = '${mine ? context.tr('You: ', 'إنتي: ') : ''}${b.lastMessageText ?? ''}';
    } else {
      preview = context.tr('No messages yet — say hi 👋', 'مفيش رسايل لسه — قولي أهلاً 👋');
    }

    return InkWell(
      onTap: () => context.push('/chat/${b.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Opacity(opacity: closed ? 0.55 : 1, child: ArtistAvatar(url: photo, name: name, size: 52)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ZType.ui(size: 15, weight: unread ? FontWeight.w800 : FontWeight.w700),
                        ),
                      ),
                      if (b.lastMessageAt != null)
                        Text(
                          listTime(context, b.lastMessageAt!),
                          style: ZType.ui(
                            size: 11.5,
                            weight: unread ? FontWeight.w700 : FontWeight.w500,
                            color: unread ? ZColors.rosewood : ZColors.muted,
                          ),
                        ),
                    ],
                  ),
                  Text(
                    '$occasion · ${DateFormat('d MMM').formatL(b.date)}${closed ? ' · ${context.tr('closed', 'مقفول')}' : ''}',
                    style: ZType.ui(size: 12, color: ZColors.muted),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ZType.ui(
                            size: 13.5,
                            weight: unread ? FontWeight.w700 : FontWeight.w500,
                            color: unread ? ZColors.ink : ZColors.muted,
                          ).copyWith(fontStyle: b.hasMessages ? FontStyle.normal : FontStyle.italic),
                        ),
                      ),
                      if (unread)
                        Container(
                          margin: const EdgeInsetsDirectional.only(start: 8),
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(color: ZColors.rosewood, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Count of chats with unread messages, as a badge on [child]
/// (client: Chats tab icon; artist: chat icon on Requests).
class ChatsBadge extends StatefulWidget {
  const ChatsBadge({super.key, required this.child});
  final Widget child;

  @override
  State<ChatsBadge> createState() => _ChatsBadgeState();
}

class _ChatsBadgeState extends State<ChatsBadge> {
  String? _key;
  Stream<int>? _count;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.read<SessionProvider>();
    final key = '${s.uid}#${s.role}';
    if (key != _key) {
      _key = key;
      final uid = s.uid;
      _count = uid == null
          ? null
          : _myBookings(uid, s.role).map((list) => list.where((b) => b.hasUnreadFor(uid)).length);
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
          label: Text(localDigits(n > 9 ? '9+' : '$n')),
          child: widget.child,
        );
      },
    );
  }
}
