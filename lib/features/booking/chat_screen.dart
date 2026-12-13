// lib/features/booking/chat_screen.dart
//
// /booking/:id/chat – in-booking chat between the client and the artist.
// Messages arrive live through a StreamProvider; each new message also
// triggers a push to the other person (Cloud Function). Photos go to
// Firebase Storage. The unsent text is kept as a Hive draft.
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';
import '../../models/message.dart';
import '../../providers/session_provider.dart';
import '../../services/booking_repo.dart';
import '../../services/local_store.dart';
import '../common/booking_widgets.dart';
import '../common/photo_picker.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        liveProvider<Booking>(() => BookingRepo.watch(bookingId)),
        liveProvider<List<ChatMessage>>(() => BookingRepo.watchMessages(bookingId)),
      ],
      child: _ChatPage(bookingId: bookingId),
    );
  }
}

class _ChatPage extends StatefulWidget {
  const _ChatPage({required this.bookingId});
  final String bookingId;

  @override
  State<_ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<_ChatPage> {
  late final _text = TextEditingController(
      text: LocalStore.drafts.get('chat_${widget.bookingId}') as String? ?? '');
  bool _sendingPhoto = false;

  String get _uid => context.read<SessionProvider>().uid!;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => LocalStore.drafts.put('chat_${widget.bookingId}', _text.text));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    try {
      await BookingRepo.sendText(widget.bookingId, _uid, text);
    } catch (e) {
      _text.text = text; // give it back so nothing is lost
      if (mounted) showSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _sendPhoto() async {
    final file = await pickPhoto(context, maxWidth: 1280);
    if (file == null) return;
    setState(() => _sendingPhoto = true);
    try {
      await BookingRepo.sendPhoto(widget.bookingId, _uid, file);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sendingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = context.watch<Live<Booking>>().data;
    final messages = context.watch<Live<List<ChatMessage>>>();
    final uid = context.select<SessionProvider, String?>((s) => s.uid);
    final asArtist = booking != null && booking.artistId == uid;
    final otherName = booking == null ? '' : (asArtist ? booking.clientName : booking.artistName);
    final otherPhoto = booking == null ? null : (asArtist ? booking.clientPhotoUrl : booking.artistPhotoUrl);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          Avatar(url: otherPhoto, name: otherName, radius: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(otherName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                if (booking != null)
                  Text('${fmtDay(context, booking.date)} · ${statusLabel(context, booking.status)}',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
              ],
            ),
          ),
        ]),
      ),
      body: Column(
        children: [
          Expanded(
            child: messages.when(
              loading: const Center(child: CircularProgressIndicator()),
              data: (list) {
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.chat_bubble_outline,
                    title: context.tr('Say hi 👋', 'قولي أهلاً 👋'),
                    message: context.tr('Agree on details like hair length, timing or the venue.',
                        'اتفقوا على التفاصيل زي طول الشعر والمواعيد والمكان.'),
                  );
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final m = list[i];
                    final newer = i > 0 ? list[i - 1] : null;
                    final showTime = newer == null ||
                        newer.senderId != m.senderId ||
                        (newer.createdAt != null &&
                            m.createdAt != null &&
                            newer.createdAt!.difference(m.createdAt!).inMinutes > 5);
                    return _Bubble(message: m, mine: m.senderId == uid, showTime: showTime);
                  },
                );
              },
            ),
          ),
          if (_sendingPhoto) const LinearProgressIndicator(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(children: [
                IconButton(
                  tooltip: context.tr('Send a photo', 'ابعتي صورة'),
                  onPressed: _sendingPhoto ? null : _sendPhoto,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: _text,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: context.tr('Message', 'رسالة'),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 6),
                ValueListenableBuilder(
                  valueListenable: _text,
                  builder: (_, v, _) => IconButton.filled(
                    tooltip: context.tr('Send', 'ابعتي'),
                    onPressed: v.text.trim().isEmpty ? null : _send,
                    icon: const Icon(Icons.send),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, required this.showTime});
  final ChatMessage message;
  final bool mine;
  final bool showTime;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final bg = mine ? t.colorScheme.primary : t.colorScheme.surface;
    final fg = mine ? Colors.white : t.colorScheme.onSurface;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: message.imageUrl != null ? const EdgeInsets.all(4) : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(18),
                border: mine ? null : Border.all(color: t.dividerColor),
              ),
              child: message.imageUrl != null
                  ? GestureDetector(
                      onTap: () => openPhoto(context, message.imageUrl!),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(
                          message.imageUrl!,
                          width: 220,
                          fit: BoxFit.cover,
                          loadingBuilder: (_, c, p) => p == null ? c : const Skeleton(height: 220, width: 220),
                        ),
                      ),
                    )
                  : Text(message.text ?? '', style: TextStyle(color: fg)),
            ),
            if (showTime)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                child: Text(
                  message.createdAt == null ? context.tr('Sending…', 'بيتبعت…') : fmtTime(context, message.createdAt!),
                  style: TextStyle(fontSize: 11, color: t.hintColor),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
