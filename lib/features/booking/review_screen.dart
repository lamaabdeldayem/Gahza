// lib/features/booking/review_screen.dart
//
// /booking/:id/review – last workflow step: the client rates the artist
// and adds photos (camera / gallery → Firebase Storage). A Cloud Function
// then recomputes the artist's rating, which updates live on her page.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/booking.dart';
import '../../providers/session_provider.dart';
import '../../repositories/booking_repository.dart';
import '../../repositories/review_repository.dart';
import '../common/photo_picker.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    return StreamProvider<LiveData<Booking?>>(
      key: ValueKey('${widget.bookingId}#$_attempt'),
      create: (_) => BookingRepository.watchBooking(widget.bookingId).asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, e) => LiveData.failed(e),
      child: _ReviewForm(onRetry: () => setState(() => _attempt++)),
    );
  }
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({required this.onRetry});
  final VoidCallback onRetry;

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();
  int _rating = 0;
  final List<XFile> _photos = [];
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final f = await pickPhoto(context, maxWidth: 1400);
    if (f != null) setState(() => _photos.add(f));
  }

  Future<void> _submit(Booking b) async {
    if (_rating == 0) {
      showSnack(context, context.trRead('Tap the stars to rate', 'دوسي على النجوم للتقييم'), error: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      await ReviewRepository.submit(
        booking: b,
        clientName: context.read<SessionProvider>().user?.name ?? b.clientName,
        rating: _rating,
        text: _text.text,
        photos: _photos,
      );
      if (!mounted) return;
      showSnack(context, context.trRead('Thank you for your review 💕', 'شكراً على تقييمك 💕'));
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveData<Booking?>>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Rate & review', 'قيّمي'))),
      body: switch (live.status) {
        LiveStatus.loading => const SkeletonList(count: 3),
        LiveStatus.failed => ErrorState(error: live.error ?? 'Unknown error', onRetry: widget.onRetry),
        LiveStatus.ready => live.data == null
            ? EmptyState(
                icon: Icons.search_off,
                title: context.tr('Booking not found', 'الحجز مش موجود'),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: _body(context, live.data!),
                ),
              ),
      },
    );
  }

  Widget _body(BuildContext context, Booking b) {
    {
        if (b.reviewed) {
          return EmptyState(
            icon: Icons.check_circle_outline,
            title: context.tr('You already reviewed this booking', 'قيّمتي الحجز ده قبل كده'),
          );
        }
        if (b.status != BookingStatus.completed) {
          return EmptyState(
            icon: Icons.hourglass_empty,
            title: context.tr('You can review after the booking is completed',
                'تقدري تقيّمي بعد ما الحجز يخلص'),
          );
        }
        final labels = [
          '',
          context.tr('Not good', 'مش حلو'),
          context.tr('Okay', 'عادي'),
          context.tr('Good', 'كويس'),
          context.tr('Very good', 'حلو أوي'),
          context.tr('Perfect!', 'تحفة!'),
        ];
        return Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Center(child: Avatar(url: b.artistPhotoUrl, name: b.artistName, radius: 40)),
              const SizedBox(height: 10),
              Center(
                child: Text(
                  context.tr('How was ${b.artistName}?', '${b.artistName} كانت إزاي؟'),
                  style: ZType.display(size: 24, color: Theme.of(context).colorScheme.onSurface),
                ),
              ),
              Center(
                child: Text(
                  '${OccasionType.byId(b.occasionType).emoji} ${OccasionType.byId(b.occasionType).label(context.isAr)}',
                  style: TextStyle(color: Theme.of(context).hintColor),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      tooltip: '$i',
                      iconSize: 44,
                      onPressed: () => setState(() => _rating = i),
                      icon: AnimatedScale(
                        scale: i <= _rating ? 1.1 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: ZColors.star,
                        ),
                      ),
                    ),
                ],
              ),
              Center(
                child: Text(labels[_rating], style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _text,
                maxLines: 5,
                maxLength: 600,
                decoration: InputDecoration(
                  labelText: context.tr('Tell other brides about it', 'احكي للعرايس التانيين'),
                  hintText: context.tr('Was she on time? Did the look last? Would you book again?',
                      'جت في ميعادها؟ اللوك ثبت؟ تحجزيها تاني؟'),
                  alignLabelWithHint: true,
                ),
                validator: (v) => (v ?? '').trim().length < 10
                    ? context.trRead('Write at least 10 characters', 'اكتبي ١٠ حروف على الأقل')
                    : null,
              ),
              const SizedBox(height: 8),
              Text(context.tr('Photos (up to 3)', 'صور (لحد ٣)'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SizedBox(
                height: 96,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < _photos.length; i++)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: Stack(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: PickedImage(_photos[i].path, width: 96, height: 96),
                          ),
                          PositionedDirectional(
                            top: 2,
                            end: 2,
                            child: InkWell(
                              onTap: () => setState(() => _photos.removeAt(i)),
                              child: const CircleAvatar(
                                radius: 12,
                                backgroundColor: Colors.black54,
                                child: Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    if (_photos.length < 3)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _addPhoto,
                        child: Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Theme.of(context).dividerColor),
                          ),
                          child: const Icon(Icons.add_a_photo_outlined),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _sending ? null : () => _submit(b),
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send),
                label: Text(context.tr('Post review', 'انشري التقييم')),
              ),
            ],
          ),
        );
    }
  }
}
