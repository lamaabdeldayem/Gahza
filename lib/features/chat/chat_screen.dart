// lib/features/chat/chat_screen.dart
//
// In-booking chat between the client and the artist (Part 4, P4-03).
// Route: /booking/:id/chat. Live from Firestore (requirement D): a message
// appears on the other side within about a second. Text and photos,
// day separators, "sending…" clock, "Seen" ticks, unread cleared on open.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';
import '../../models/booking_flow.dart';
import '../../models/message.dart';
import '../../providers/session_provider.dart';
import '../../repositories/booking_repository.dart';
import '../../repositories/chat_repository.dart';
import '../../services/push_service.dart';
import '../../services/storage_service.dart';
import '../booking/booking_widgets.dart';
import '../client/artist_widgets.dart';
import 'chat_logic.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _page = 60;

  late Stream<Booking?> _booking;
  late Stream<List<ChatMessage>> _messages;
  int _limit = _page;
  int _uploading = 0;
  bool _markingRead = false;
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _booking = BookingRepository.watchBooking(widget.bookingId);
    _messages = ChatRepository.watchMessages(widget.bookingId, limit: _limit);
    PushService.openChatId = widget.bookingId;
  }

  @override
  void dispose() {
    if (PushService.openChatId == widget.bookingId) PushService.openChatId = null;
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reload({bool more = false}) => setState(() {
        if (more) _limit += _page;
        _booking = BookingRepository.watchBooking(widget.bookingId);
        _messages = ChatRepository.watchMessages(widget.bookingId, limit: _limit);
      });

  // --------------------------------------------------------------- actions
  Future<void> _sendText(Booking b, String uid) async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    _focus.requestFocus();
    try {
      await ChatRepository.sendText(b, uid, text);
    } catch (e) {
      if (!mounted) return;
      if (_text.text.isEmpty) _text.text = text; // give the text back
      showSnack(context, context.trRead("Couldn't send: $e", 'الرسالة متبعتتش: $e'), error: true);
    }
  }

  Future<void> _sendPhoto(Booking b, String uid) async {
    ImageSource? source = ImageSource.gallery;
    if (!kIsWeb) {
      source = await showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(context.tr('Take a photo', 'صوري')),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(context.tr('Choose from gallery', 'اختاري من الصور')),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
    }
    if (source == null) return;
    final file = await StorageService.pick(source, maxWidth: 1400);
    if (file == null || !mounted) return;
    setState(() => _uploading++);
    try {
      await ChatRepository.sendPhoto(b, uid, file);
    } catch (e) {
      if (mounted) showSnack(context, context.trRead("Couldn't send the photo: $e", 'الصورة متبعتتش: $e'), error: true);
    } finally {
      if (mounted) setState(() => _uploading--);
    }
  }

  /// Clears the unread dot when the other person wrote something new.
  void _maybeMarkRead(Booking b, String uid) {
    if (_markingRead || !b.hasUnreadFor(uid)) return;
    _markingRead = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ChatRepository.markRead(b, uid).catchError((_) {}).whenComplete(() => _markingRead = false);
    });
  }

  Widget _messagesBody(BuildContext context, AsyncSnapshot<List<ChatMessage>> ms, Booking b, String name,
      bool iAmClient, String uid, DateTime? otherRead) {
    if (ms.hasError) return ErrorState(error: ms.error!, onRetry: _reload);
    if (!ms.hasData) return const Center(child: CircularProgressIndicator());
    final list = [...ms.data!]..sort((a, c) => sentAt(c).compareTo(sentAt(a)));
    if (list.isEmpty && _uploading == 0) {
      return _EmptyChat(
        name: name,
        iAmClient: iAmClient,
        closed: chatIsClosed(b),
        onPick: (s) {
          _text.text = s;
          _text.selection = TextSelection.collapsed(offset: s.length);
          _focus.requestFocus();
        },
      );
    }
    return _MessageList(
      messages: list,
      uid: uid,
      otherReadAt: otherRead,
      uploading: _uploading,
      hasMore: ms.data!.length >= _limit,
      onLoadMore: () => _reload(more: true),
    );
  }

  // ----------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final uid = context.select<SessionProvider, String?>((s) => s.uid) ?? '';
    return StreamBuilder<Booking?>(
      stream: _booking,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(appBar: AppBar(), body: ErrorState(error: snap.error!, onRetry: _reload));
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }
        final b = snap.data;
        if (b == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.search_off_rounded,
              title: context.tr('Chat not found', 'الشات مش موجود'),
              message: context.tr('This booking may have been removed.', 'ممكن الحجز يكون اتمسح.'),
            ),
          );
        }
        _maybeMarkRead(b, uid);

        final iAmClient = b.clientId == uid;
        final otherName = (iAmClient ? b.artistName : b.clientName).trim();
        final name = otherName.isEmpty
            ? (iAmClient ? context.tr('Your artist', 'الأرتست') : context.tr('Client', 'العميلة'))
            : otherName;
        final photo = iAmClient ? b.artistPhotoUrl : b.clientPhotoUrl;
        final otherRead = b.chatRead[iAmClient ? b.artistId : b.clientId];

        return Scaffold(
          backgroundColor: ZColors.porcelain,
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(
              children: [
                ArtistAvatar(url: photo, name: name, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ZType.ui(size: 15.5, weight: FontWeight.w700)),
                      Text(
                        iAmClient ? context.tr('Your artist', 'الأرتست بتاعتك') : context.tr('Client', 'العميلة'),
                        style: ZType.ui(size: 12, color: ZColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                children: [
                  _BookingStrip(booking: b, by: iAmClient ? BookingActor.client : BookingActor.artist),
                  Expanded(
                    child: StreamBuilder<List<ChatMessage>>(
                      stream: _messages,
                      builder: (context, ms) {
                        final left = iAmClient ? clientMessagesLeft(b) : null;
                        final Widget bottom;
                        if (chatIsClosed(b)) {
                          bottom = _ClosedNote(status: b.status);
                        } else if (left == 0) {
                          bottom = _LimitNote(name: name);
                        } else {
                          bottom = Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (left != null) _LimitHint(left: left, name: name),
                              _Composer(
                                controller: _text,
                                focus: _focus,
                                hint: context.tr('Message $name…', 'اكتبي لـ $name…'),
                                onSend: () => _sendText(b, uid),
                                onPhoto: () => _sendPhoto(b, uid),
                              ),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            Expanded(child: _messagesBody(context, ms, b, name, iAmClient, uid, otherRead)),
                            bottom,
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------ booking strip
class _BookingStrip extends StatelessWidget {
  const _BookingStrip({required this.booking, required this.by});
  final Booking booking;
  final BookingActor by;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final occasion = OccasionType.byId(b.occasionType).label(context.isAr);
    return Material(
      color: ZColors.surface,
      child: InkWell(
        onTap: () => context.push('/booking/${b.id}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: ZColors.line))),
          child: Row(
            children: [
              Icon(Icons.event_outlined, size: 18, color: ZColors.rosewoodDark),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$occasion · ${bookingWhen(context, b)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ZType.ui(size: 13, weight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(status: b.status, by: by),
              Icon(Icons.chevron_right_rounded, color: ZColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- message list
class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.messages,
    required this.uid,
    required this.otherReadAt,
    required this.uploading,
    required this.hasMore,
    required this.onLoadMore,
  });

  /// Newest first (the list is reversed, so the newest sits at the bottom).
  final List<ChatMessage> messages;
  final String uid;
  final DateTime? otherReadAt;
  final int uploading;
  final bool hasMore;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final extraTop = hasMore ? 1 : 0;
    final extraBottom = uploading > 0 ? 1 : 0;
    // Only the newest message I sent gets the "Seen" label.
    final lastMine = messages.indexWhere((m) => m.senderId == uid);

    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      itemCount: messages.length + extraTop + extraBottom,
      itemBuilder: (context, index) {
        if (extraBottom == 1 && index == 0) return _UploadingBubble(count: uploading);
        final i = index - extraBottom;
        if (i == messages.length) {
          return Center(
            child: TextButton.icon(
              onPressed: onLoadMore,
              icon: const Icon(Icons.history_rounded, size: 18),
              label: Text(context.tr('Load earlier messages', 'رسايل أقدم')),
            ),
          );
        }
        final m = messages[i];
        final older = i + 1 < messages.length ? messages[i + 1] : null;
        final newer = i > 0 ? messages[i - 1] : null;
        final newDay = older == null || !sameDay(sentAt(older), sentAt(m));
        final joinsOlder = older != null && !newDay && sameRun(older, m);
        final endsRun = newer == null || !sameRun(m, newer);
        final mine = m.senderId == uid;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (newDay) _DaySeparator(date: sentAt(m)),
            Padding(
              padding: EdgeInsets.only(top: joinsOlder ? 3 : 10),
              child: _Bubble(
                message: m,
                mine: mine,
                showTime: endsRun,
                seen: mine && i == lastMine && seenBy(otherReadAt, m),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: ZColors.blush, borderRadius: BorderRadius.circular(999)),
            child: Text(dayLabel(context, date),
                style: ZType.ui(size: 11.5, weight: FontWeight.w700, color: ZColors.blushText)),
          ),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, required this.showTime, required this.seen});
  final ChatMessage message;
  final bool mine;
  final bool showTime;
  final bool seen;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final maxW = MediaQuery.sizeOf(context).width.clamp(0, 760) * 0.74;
    const r = Radius.circular(18);
    const tail = Radius.circular(6);
    final shape = BorderRadius.only(
      topLeft: r,
      topRight: r,
      bottomLeft: !mine && showTime ? tail : r,
      bottomRight: mine && showTime ? tail : r,
    );
    final fg = mine ? Colors.white : ZColors.ink;

    final Widget content = m.isPhoto
        ? GestureDetector(
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => Dialog(
                clipBehavior: Clip.antiAlias,
                child: InteractiveViewer(child: netImage(m.imageUrl!, fit: BoxFit.contain)),
              ),
            ),
            child: ClipRRect(
              borderRadius: shape,
              child: SizedBox(
                width: 220,
                height: 260,
                child: Semantics(
                  label: context.tr('Photo', 'صورة'),
                  child: netImage(m.imageUrl!, fit: BoxFit.cover, alignment: Alignment.center),
                ),
              ),
            ),
          )
        : GestureDetector(
            onLongPress: () {
              Clipboard.setData(ClipboardData(text: m.text ?? ''));
              showSnack(context, context.trRead('Copied', 'اتنسخ'));
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: mine ? ZColors.rosewood : ZColors.surface,
                borderRadius: shape,
                border: mine ? null : Border.all(color: ZColors.line),
              ),
              child: Text(m.text ?? '', style: ZType.ui(size: 14.5, color: fg).copyWith(height: 1.35)),
            ),
          );

    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        ConstrainedBox(constraints: BoxConstraints(maxWidth: maxW.toDouble()), child: content),
        if (showTime || m.pending)
          Padding(
            padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.pending) ...[
                  Icon(Icons.schedule_rounded, size: 12, color: ZColors.muted),
                  const SizedBox(width: 3),
                  Text(context.tr('Sending…', 'بيتبعت…'), style: ZType.ui(size: 11, color: ZColors.muted)),
                ] else ...[
                  Text(TimeOfDay.fromDateTime(sentAt(m)).format(context), style: ZType.ui(size: 11, color: ZColors.muted)),
                  if (mine) ...[
                    const SizedBox(width: 4),
                    Icon(seen ? Icons.done_all_rounded : Icons.done_rounded,
                        size: 14, color: seen ? ZColors.rosewood : ZColors.muted),
                    if (seen) ...[
                      const SizedBox(width: 2),
                      Text(context.tr('Seen', 'اتشافت'),
                          style: ZType.ui(size: 11, weight: FontWeight.w600, color: ZColors.rosewood)),
                    ],
                  ],
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _UploadingBubble extends StatelessWidget {
  const _UploadingBubble({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Container(
            width: 220,
            height: 120,
            decoration: BoxDecoration(color: ZColors.blush, borderRadius: BorderRadius.circular(18)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                    width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.6, color: ZColors.rosewood)),
                const SizedBox(height: 10),
                Text(
                  count > 1
                      ? context.tr('Sending $count photos…', 'بيتبعت $count صور…')
                      : context.tr('Sending photo…', 'الصورة بتتبعت…'),
                  style: ZType.ui(size: 12.5, weight: FontWeight.w600, color: ZColors.blushText),
                ),
              ],
            ),
          ),
        ),
      );
}

// ----------------------------------------------------------------- empty
class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.name, required this.iAmClient, required this.closed, required this.onPick});
  final String name;
  final bool iAmClient;
  final bool closed;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final suggestions = iAmClient
        ? [
            context.tr('Hi! Is the date still free?', 'أهلاً! اليوم لسه فاضي؟'),
            context.tr('Can I send you a photo of my dress?', 'ممكن أبعتلك صورة الفستان؟'),
            context.tr('Do you bring lashes?', 'بتجيبي رموش معاكي؟'),
          ]
        : [
            context.tr('Hi! Thanks for your request 💕', 'أهلاً! شكراً على طلبك 💕'),
            context.tr('Can you send a photo of your dress?', 'ممكن تبعتيلي صورة الفستان؟'),
            context.tr('Is there parking near the venue?', 'في ركنة جنب المكان؟'),
          ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: ZColors.blush, shape: BoxShape.circle),
              child: const Icon(Icons.chat_bubble_outline_rounded, color: ZColors.rosewood, size: 28),
            ),
            const SizedBox(height: 14),
            Text(
              closed ? context.tr('No messages', 'مفيش رسايل') : context.tr('Say hi to $name', 'قولي أهلاً لـ $name'),
              textAlign: TextAlign.center,
              style: ZType.display(size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              closed
                  ? context.tr('This booking is closed.', 'الحجز ده اتقفل.')
                  : context.tr('Ask about the look, timing or anything else.', 'اسألي عن اللوك أو المواعيد أو أي حاجة.'),
              textAlign: TextAlign.center,
              style: ZType.ui(size: 13.5, color: ZColors.muted),
            ),
            if (!closed) ...[
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in suggestions)
                    ActionChip(
                      label: Text(s),
                      onPressed: () => onPick(s),
                      backgroundColor: ZColors.surface,
                      side: BorderSide(color: ZColors.line),
                      labelStyle: ZType.ui(size: 13, weight: FontWeight.w600),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- composer
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.hint,
    required this.onSend,
    required this.onPhoto,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final VoidCallback onSend;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ZColors.surface,
        border: Border(top: BorderSide(color: ZColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: context.tr('Send a photo', 'ابعتي صورة'),
                onPressed: onPhoto,
                icon: Icon(Icons.add_photo_alternate_outlined, color: ZColors.rosewoodDark),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  minLines: 1,
                  maxLines: 5,
                  // Plain text keyboard so Enter sends (on web and phones).
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.send,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [LengthLimitingTextInputFormatter(ChatRepository.maxLength)],
                  onSubmitted: (_) => onSend(),
                  onEditingComplete: () {}, // keep the keyboard open after sending
                  decoration: InputDecoration(
                    hintText: hint,
                    isDense: true,
                    filled: true,
                    fillColor: ZColors.porcelain,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: ZColors.line)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: ZColors.rosewood)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, v, _) {
                  final canSend = v.text.trim().isNotEmpty;
                  return IconButton.filled(
                    tooltip: context.tr('Send', 'ابعتي'),
                    onPressed: canSend ? onSend : null,
                    style: IconButton.styleFrom(
                      backgroundColor: ZColors.rosewood,
                      disabledBackgroundColor: ZColors.line,
                      fixedSize: const Size(46, 46),
                    ),
                    icon: Icon(Icons.send_rounded, color: canSend ? Colors.white : ZColors.muted, size: 20),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClosedNote extends StatelessWidget {
  const _ClosedNote({required this.status});
  final BookingStatus status;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: ZColors.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 18, color: ZColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status == BookingStatus.declined
                        ? context.tr('This request was declined, so the chat is read-only.', 'الطلب ده اترفض، فالشات للقراية بس.')
                        : context.tr('This booking was cancelled, so the chat is read-only.', 'الحجز ده اتلغى، فالشات للقراية بس.'),
                    style: ZType.ui(size: 13, color: ZColors.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Small line above the composer while the client waits for a first reply.
class _LimitHint extends StatelessWidget {
  const _LimitHint({required this.left, required this.name});
  final int left;
  final String name;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: ZColors.surface,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Text(
          context.tr(
            '$left ${left == 1 ? 'message' : 'messages'} left until $name replies',
            'فاضل $left رسايل لحد ما $name ترد',
          ),
          style: ZType.ui(size: 12, color: ZColors.muted),
        ),
      );
}

/// Shown instead of the composer once the client used up the messages
/// allowed before the artist's first reply.
class _LimitNote extends StatelessWidget {
  const _LimitNote({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: ZColors.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.hourglass_top_rounded, size: 18, color: ZColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(
                      "You've sent $kClientMessagesBeforeReply messages. You can write again once $name replies.",
                      'بعتي $kClientMessagesBeforeReply رسايل. تقدري تكتبي تاني لما $name ترد.',
                    ),
                    style: ZType.ui(size: 13, color: ZColors.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
