// lib/features/client/artist_profile_screen.dart
//
// /artists/:id — follows "04 · Artist profile" of the Gahza design canvas.
// The artist document comes from a StreamProvider (rating, prices and the AI
// review summary update live); portfolio and reviews stream underneath.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';


import '../../core/layout.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/app_user.dart';
import '../../models/artist.dart';
import '../../models/review.dart';
import '../../providers/session_provider.dart';
import '../../repositories/artist_repository.dart';
import '../../repositories/review_repository.dart';
import '../../services/location_service.dart';
import 'artist_widgets.dart';

class ArtistProfileScreen extends StatefulWidget {
  const ArtistProfileScreen({super.key, required this.artistId});
  final String artistId;

  @override
  State<ArtistProfileScreen> createState() => _ArtistProfileScreenState();
}

class _ArtistProfileScreenState extends State<ArtistProfileScreen> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    return StreamProvider<LiveData<ArtistProfile?>>(
      key: ValueKey('${widget.artistId}#$_attempt'),
      create: (_) => ArtistRepository.watchArtist(widget.artistId).asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, error) => LiveData.failed(error),
      child: _ArtistProfileView(onRetry: () => setState(() => _attempt++)),
    );
  }
}

class _ArtistProfileView extends StatelessWidget {
  const _ArtistProfileView({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveData<ArtistProfile?>>();
    switch (live.status) {
      case LiveStatus.loading:
        return Scaffold(
          appBar: AppBar(),
          body: const Column(
            children: [
              Skeleton(height: 240, radius: 0),
              Expanded(child: SkeletonList(count: 2)),
            ],
          ),
        );
      case LiveStatus.failed:
        return Scaffold(
          appBar: AppBar(),
          body: ErrorState(error: live.error ?? 'Unknown error', onRetry: onRetry),
        );
      case LiveStatus.ready:
        final artist = live.data;
        if (artist == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.person_off_outlined,
              title: context.tr('Artist not found', 'الأرتست مش موجودة'),
            ),
          );
        }
        return _ArtistPage(artist: artist);
    }
  }
}

enum _Tab { portfolio, services, reviews }

class _ArtistPage extends StatefulWidget {
  const _ArtistPage({required this.artist});
  final ArtistProfile artist;

  @override
  State<_ArtistPage> createState() => _ArtistPageState();
}

class _ArtistPageState extends State<_ArtistPage> {
  _Tab _tab = _Tab.portfolio;

  // Created once, so rebuilds don't re-subscribe to Firestore.
  late final Stream<List<PortfolioItem>> _portfolio = ArtistRepository.watchPortfolio(widget.artist.uid);
  late final Stream<List<Review>> _reviews = ArtistRepository.watchReviews(widget.artist.uid);

  @override
  Widget build(BuildContext context) {
    final artist = widget.artist;
    final t = Theme.of(context);
    final isClient = context.select<SessionProvider, bool>((s) => s.role == UserRole.client);

    return Scaffold(
      bottomNavigationBar: isClient ? _PriceBar(artist: artist) : null,
      body: StreamBuilder<List<PortfolioItem>>(
        stream: _portfolio,
        builder: (context, snap) {
          final photos = snap.data ?? const <PortfolioItem>[];
          final cover = artist.coverUrl ?? (photos.isNotEmpty ? photos.first.url : null);

          return Stack(
            children: [
              SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: Layout.isShort(context) ? 200 : 300,
                      child: cover == null
                          ? _CoverFallback(name: artist.displayName)
                          : netImage(cover, alignment: const Alignment(0, -0.45)),
                    ),
                    Transform.translate(
                      offset: const Offset(0, -28),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: t.scaffoldBackgroundColor,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                        ),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _NameRow(artist: artist),
                                  const SizedBox(height: 13),
                                  _Stats(artist: artist, looks: photos.length),
                                  if ((artist.reviewSummary ?? '').trim().isNotEmpty) ...[
                                    const SizedBox(height: 13),
                                    _AiSummary(text: artist.reviewSummary!),
                                  ],
                                  if (artist.bio.trim().isNotEmpty) ...[
                                    const SizedBox(height: 13),
                                    Text(artist.bio,
                                        style: ZType.ui(size: 13.5, color: t.colorScheme.onSurface)
                                            .copyWith(height: 1.5)),
                                  ],
                                  if (artist.lat != null && artist.lng != null) ...[
                                    const SizedBox(height: 13),
                                    _StudioMap(artist: artist),
                                  ],
                                  const SizedBox(height: 13),
                                  _Tabs(value: _tab, onChanged: (v) => setState(() => _tab = v)),
                                  const SizedBox(height: 13),
                                  switch (_tab) {
                                    _Tab.portfolio => _PortfolioGrid(
                                        photos: photos,
                                        loading: !snap.hasData && !snap.hasError,
                                        failed: snap.hasError,
                                      ),
                                    _Tab.services => _ServicesList(artist: artist),
                                    _Tab.reviews => _ReviewsList(stream: _reviews),
                                  },
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Round buttons on top of the photo (design: back + save).
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(
                      children: [
                        PhotoCircleButton(
                          icon: Icons.chevron_left,
                          tooltip: context.tr('Back', 'رجوع'),
                          onPressed: () =>
                              context.canPop() ? context.pop() : context.go('/client/discover'),
                        ),
                        const Spacer(),
                        FavoriteButton(artist: artist, onPhoto: true),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Header when the artist has no photos yet: aubergine with her initials.
class _CoverFallback extends StatelessWidget {
  const _CoverFallback({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ZColors.aubergine,
      child: Center(
        child: Text(initialsOf(name), style: ZType.display(size: 84, color: ZColors.pinkLight)),
      ),
    );
  }
}

class _NameRow extends StatelessWidget {
  const _NameRow({required this.artist});
  final ArtistProfile artist;

  String _kind(BuildContext context) {
    final cats = artist.services.map((s) => s.category).toSet();
    if (cats.length > 1) return context.tr('Makeup & hair', 'ميكب وشعر');
    if (cats.contains(ServiceCategory.hair)) return context.tr('Hairstylist', 'كوافيرة');
    return context.tr('Makeup artist', 'ميكب أرتست');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final details = [
      _kind(context),
      if (artist.areas.isNotEmpty) artist.areas.first,
      artist.travelFee > 0
          ? context.tr('home visits from ${egp(artist.travelFee)}', 'زيارات البيت من ${egp(artist.travelFee)}')
          : context.tr('home visits', 'زيارات البيت'),
    ].join(' · ');

    return Row(
      children: [
        ArtistAvatar(url: artist.photoUrl, name: artist.displayName, size: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(artist.displayName,
                        style: ZType.display(size: 27, color: t.colorScheme.onSurface)),
                  ),
                  if (artist.verified) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: context.tr('Verified artist', 'أرتست موثّقة'),
                      child: const Icon(Icons.verified, size: 19, color: ZColors.rosewood),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(details, style: ZType.ui(size: 12.5, color: t.hintColor)),
              DistanceLabel(artist: artist, size: 12.5),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.artist, required this.looks});
  final ArtistProfile artist;
  final int looks;

  @override
  Widget build(BuildContext context) {
    Widget box(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: ZType.ui(size: 16, weight: FontWeight.w700)),
                Text(label, style: ZType.ui(size: 11, color: Theme.of(context).hintColor)),
              ],
            ),
          ),
        );

    final reviews = artist.reviewCount;
    return Row(
      children: [
        box(
          reviews == 0 ? context.tr('New', 'جديدة') : '${localDigits(artist.rating.toStringAsFixed(1))} ★',
          reviews == 0
              ? context.tr('no reviews yet', 'لسه مفيش تقييمات')
              : context.tr('$reviews reviews', '$reviews تقييم'),
        ),
        const SizedBox(width: 8),
        box('${artist.services.length}', context.tr('services', 'خدمات')),
        const SizedBox(width: 8),
        box('$looks', context.tr('looks', 'لوكات')),
      ],
    );
  }
}

class _AiSummary extends StatelessWidget {
  const _AiSummary({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(color: ZColors.blush, borderRadius: BorderRadius.circular(16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.auto_awesome, size: 18, color: ZColors.rosewoodDark),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: ZType.ui(size: 12.5, color: const Color(0xFF3A2A36)).copyWith(height: 1.45),
                children: [
                  TextSpan(
                    text: context.tr('AI review summary: ', 'ملخص التقييمات: '),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Segmented tabs: grey track, white selected pill (design).
class _Tabs extends StatelessWidget {
  const _Tabs({required this.value, required this.onChanged});
  final _Tab value;
  final ValueChanged<_Tab> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final labels = {
      _Tab.portfolio: context.tr('Portfolio', 'الشغل'),
      _Tab.services: context.tr('Services', 'الخدمات'),
      _Tab.reviews: context.tr('Reviews', 'التقييمات'),
    };
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF34223A) : const Color(0xFFF1EAE8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final tab in _Tab.values)
            Expanded(
              child: Semantics(
                selected: tab == value,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(tab),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tab == value ? t.colorScheme.surface : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: tab == value
                          ? const [BoxShadow(color: Color(0x14221A24), blurRadius: 3, offset: Offset(0, 1))]
                          : null,
                    ),
                    child: Text(labels[tab]!,
                        style: ZType.ui(
                          size: 13,
                          weight: FontWeight.w700,
                          color: tab == value ? t.colorScheme.onSurface : t.hintColor,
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

class _PortfolioGrid extends StatelessWidget {
  const _PortfolioGrid({required this.photos, required this.loading, required this.failed});
  final List<PortfolioItem> photos;
  final bool loading;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Text(context.tr('Couldn\'t load photos.', 'مقدرناش نحمّل الصور.'),
          style: TextStyle(color: Theme.of(context).colorScheme.error));
    }
    if (loading) {
      return const Row(
        children: [
          Expanded(child: Skeleton(height: 118)),
          SizedBox(width: 6),
          Expanded(child: Skeleton(height: 118)),
          SizedBox(width: 6),
          Expanded(child: Skeleton(height: 118)),
        ],
      );
    }
    if (photos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(context.tr('No photos yet.', 'لسه مفيش صور.'),
            textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 0.92,
      ),
      itemCount: photos.length,
      itemBuilder: (context, i) => GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            clipBehavior: Clip.antiAlias,
            child: InteractiveViewer(child: netImage(photos[i].url, fit: BoxFit.contain)),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: netImage(photos[i].url),
        ),
      ),
    );
  }
}

String _duration(int minutes) {
  if (minutes < 60) return appIsArabic ? localDigits('$minutes دقيقة') : '$minutes min';
  final hours = minutes / 60;
  final n = hours == hours.roundToDouble() ? '${hours.round()}' : hours.toStringAsFixed(1);
  return appIsArabic ? localDigits('$n ساعة') : '$n h';
}

class _ServicesList extends StatelessWidget {
  const _ServicesList({required this.artist});
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget row(String name, String? extra, String price, {bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: t.colorScheme.outlineVariant)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(TextSpan(
                  style: ZType.ui(size: 13, weight: FontWeight.w600),
                  children: [
                    TextSpan(text: name),
                    if (extra != null)
                      TextSpan(text: ' · $extra', style: TextStyle(color: t.hintColor, fontWeight: FontWeight.w500)),
                  ],
                )),
              ),
              Text(price, style: ZType.ui(size: 13, weight: FontWeight.w700)),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          for (final s in artist.services)
            row(s.name, _duration(s.minutes), s.priceMax > s.priceMin ? '${egp(s.priceMin)}+' : egp(s.priceMin)),
          if (artist.areaFees.isEmpty)
            row(
              context.tr('Home-visit travel fee', 'رسوم الانتقال للبيت'),
              null,
              artist.travelFee > 0 ? context.tr('from ${egp(artist.travelFee)}', 'من ${egp(artist.travelFee)}') : context.tr('free', 'مجاناً'),
              last: true,
            )
          else
            for (final (i, area) in artist.areas.indexed)
              row(
                context.tr('Travel to $area', 'الانتقال لـ$area'),
                null,
                artist.travelFeeFor(area) > 0 ? egp(artist.travelFeeFor(area)) : context.tr('free', 'مجاناً'),
                last: i == artist.areas.length - 1,
              ),
        ],
      ),
    );
  }
}

class _ReviewsList extends StatelessWidget {
  const _ReviewsList({required this.stream});
  final Stream<List<Review>> stream;

  /// Sends the review to the admin moderation queue (/admin/reviews).
  Future<void> _report(BuildContext context, Review r, String uid) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Report this review?', 'تبلّغي عن التقييم ده؟')),
        content: TextField(
          controller: reason,
          maxLength: 200,
          decoration: InputDecoration(hintText: ctx.tr('Why? (optional)', 'ليه؟ (اختياري)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('Report', 'بلّغي'))),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (ok != true || !context.mounted) return;
    try {
      await ReviewRepository.report(r.id, uid, text);
      if (context.mounted) {
        showSnack(context, context.trRead('Thanks – an admin will check it.', 'شكراً – الأدمن هيراجعه.'));
      }
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return StreamBuilder<List<Review>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Text(context.tr('Couldn\'t load reviews.', 'مقدرناش نحمّل التقييمات.'),
              style: TextStyle(color: t.colorScheme.error));
        }
        if (!snap.hasData) return const Skeleton(height: 72, radius: 16);
        final reviews = snap.data!;
        if (reviews.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(context.tr('No reviews yet.', 'لسه مفيش تقييمات.'),
                textAlign: TextAlign.center, style: TextStyle(color: t.hintColor)),
          );
        }
        final arabic = context.isAr;
        final uid = context.read<SessionProvider>().uid;
        return Column(
          children: [
            for (final r in reviews)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: t.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.colorScheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            [
                              r.clientName,
                              if (r.occasionType != null) OccasionType.byId(r.occasionType).label(arabic),
                            ].join(' · '),
                            style: ZType.ui(size: 13, weight: FontWeight.w700),
                          ),
                        ),
                        Text('★' * r.rating,
                            style: ZType.ui(size: 12, weight: FontWeight.w700, color: ZColors.rosewoodDark)),
                        if (uid != null && uid != r.clientId && !r.reported)
                          IconButton(
                            tooltip: context.tr('Report review', 'بلّغي عن التقييم'),
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            icon: Icon(Icons.flag_outlined, color: t.hintColor),
                            onPressed: () => _report(context, r, uid),
                          ),
                      ],
                    ),
                    if (r.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(r.text, style: ZType.ui(size: 12.5, color: t.colorScheme.onSurface).copyWith(height: 1.4)),
                    ],
                    if (r.createdAt != null) ...[
                      const SizedBox(height: 4),
                      Text(DateFormat.yMMMd().formatL(r.createdAt!), style: ZType.ui(size: 11, color: t.hintColor)),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// White bottom bar: starting price + "Request booking" (design).
class _PriceBar extends StatelessWidget {
  const _PriceBar({required this.artist});
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        border: Border(top: BorderSide(color: t.colorScheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: ContentWidth(
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('Starting from', 'يبدأ من'),
                      style: ZType.ui(size: 11, weight: FontWeight.w600, color: t.hintColor)),
                  Text(egp(artist.priceFrom), style: ZType.ui(size: 19, weight: FontWeight.w700)),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: FilledButton(
                  onPressed: () => context.push('/client/book/${artist.uid}'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                  child: Text(context.tr('Request booking', 'اطلبي حجز')),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

/// Where the artist receives clients: only the general area and distance.
/// The exact pin is shown on the booking once it is confirmed.
class _StudioMap extends StatelessWidget {
  const _StudioMap({required this.artist});
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final area = LocationService.nearestArea(artist.lat!, artist.lng!);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.storefront_outlined, size: 17, color: ZColors.rosewoodDark),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      area == null
                          ? context.tr('Has a studio', 'عندها استوديو')
                          : context.tr('Studio in $area', 'استوديو في $area'),
                      style: ZType.ui(size: 13.5, weight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DistanceLabel(artist: artist, size: 12.5),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                context.tr('Exact location is shared once your booking is confirmed.',
                    'العنوان بالظبط بيظهر بعد تأكيد الحجز.'),
                style: ZType.ui(size: 12, color: t.hintColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
