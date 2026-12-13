// lib/features/client/artist_detail_screen.dart
//
// /artists/:id – an artist's public page. Live (StreamProviders) profile,
// portfolio and reviews; AI review summary (Gemini, cached in Hive);
// distance & travel time from the client (GPS + OSRM REST API); next two
// weeks of availability; look-match score; favourite; book.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/pricing.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/app_user.dart';
import '../../models/artist.dart';
import '../../models/review.dart';
import '../../providers/discover_provider.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/session_provider.dart';
import '../../services/ai_service.dart';
import '../../services/artist_repo.dart';
import '../../services/local_store.dart';
import '../../services/location_service.dart';
import '../../services/review_repo.dart';
import '../../services/route_service.dart';
import '../common/booking_widgets.dart';
import '../common/photo_picker.dart';

class ArtistDetailScreen extends StatelessWidget {
  const ArtistDetailScreen({super.key, required this.artistId});
  final String artistId;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        liveProvider<ArtistProfile>(() => ArtistRepo.watchProfile(artistId)),
        liveProvider<List<PortfolioItem>>(() => ArtistRepo.watchPortfolio(artistId)),
        liveProvider<List<Review>>(() => ReviewRepo.watchForArtist(artistId)),
      ],
      child: const _ArtistPage(),
    );
  }
}

class _ArtistPage extends StatelessWidget {
  const _ArtistPage();

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<ArtistProfile>>();
    final isClient = context.select<SessionProvider, bool>((s) => s.role == UserRole.client);
    if (!live.hasData) {
      return Scaffold(appBar: AppBar(), body: live.when(data: (_) => const SizedBox()));
    }
    final a = live.data!;
    if (a.displayName.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
            icon: Icons.person_off_outlined, title: context.tr('Artist not found', 'الأرتست مش موجودة')),
      );
    }
    // keep the offline favourite card fresh
    context.read<FavoritesProvider>().refresh(a);
    final fav = context.select<FavoritesProvider, bool>((f) => f.contains(a.uid));
    final t = Theme.of(context);
    final ar = context.isAr;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 230,
            pinned: true,
            stretch: true,
            actions: [
              if (isClient)
                IconButton(
                  tooltip: context.tr('Favorite', 'المفضلة'),
                  onPressed: () => context.read<FavoritesProvider>().toggle(a),
                  icon: Icon(fav ? Icons.favorite : Icons.favorite_border,
                      color: fav ? t.colorScheme.primary : null),
                ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Hero(
                tag: 'cover-${a.uid}',
                child: a.coverUrl == null
                    ? Container(color: t.colorScheme.primary.withValues(alpha: 0.15))
                    : Image.network(a.coverUrl!, fit: BoxFit.cover),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
            sliver: SliverList.list(children: [
              Row(
                children: [
                  Avatar(url: a.photoUrl, name: a.displayName, radius: 32),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(
                            child: Text(a.displayName,
                                style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                          ),
                          if (a.verified) ...[const SizedBox(width: 6), const VerifiedBadge(size: 20)],
                        ]),
                        const SizedBox(height: 4),
                        Row(children: [
                          RatingLabel(rating: a.rating, count: a.reviewCount),
                          if ((a.instagram ?? '').isNotEmpty) ...[
                            const SizedBox(width: 12),
                            Text('@${a.instagram}', style: TextStyle(color: t.hintColor)),
                          ],
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
              if (a.bio.isNotEmpty) ...[const SizedBox(height: 14), Text(a.bio)],
              _LookMatchNote(artist: a),
              if (isClient) _DistanceCard(artist: a),
              const _ReviewSummary(),
              SectionTitle(context.tr('Services & prices', 'الخدمات والأسعار')),
              if (a.services.isEmpty)
                Text(context.tr('No services yet', 'مفيش خدمات لسه'), style: TextStyle(color: t.hintColor)),
              for (final s in a.services)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(s.category == ServiceCategory.makeup ? Icons.brush_outlined : Icons.content_cut),
                  title: Text(ServiceTemplate.byId(s.id)?.label(ar) ?? s.name),
                  subtitle: Text('${s.minutes} ${context.tr('min', 'دقيقة')}'),
                  trailing: Text(
                    PriceRange(s.priceMin, s.priceMax).format(),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              if (a.travelFee > 0)
                Text(
                  context.tr('+ travel fee from ${egp(a.travelFee)}', '+ مواصلات من ${egp(a.travelFee)}'),
                  style: TextStyle(color: t.hintColor),
                ),
              SectionTitle(context.tr('Occasions & areas', 'المناسبات والمناطق')),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final o in a.occasions)
                  Chip(label: Text('${OccasionType.byId(o).emoji} ${OccasionType.byId(o).label(ar)}')),
                for (final area in a.areas)
                  Chip(avatar: const Icon(Icons.place_outlined, size: 16), label: Text(area)),
              ]),
              SectionTitle(context.tr('Next two weeks', 'الأسبوعين الجايين')),
              _Availability(artist: a),
              SectionTitle(context.tr('Portfolio', 'الشغل'),
                  trailing: Text('${a.portfolioCount}', style: TextStyle(color: t.hintColor))),
              const _PortfolioGrid(),
              SectionTitle(context.tr('Reviews', 'التقييمات'),
                  trailing: RatingLabel(rating: a.rating, count: a.reviewCount)),
              const _ReviewsList(),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: !isClient
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    if (a.priceFrom > 0)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.tr('from', 'من'), style: TextStyle(color: t.hintColor)),
                            Text(egp(a.priceFrom),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                          ],
                        ),
                      ),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: a.services.isEmpty ? null : () => context.push('/client/book/${a.uid}'),
                        icon: const Icon(Icons.event_available),
                        label: Text(context.tr('Book for my occasion', 'احجزي لمناسبتك')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// "Matches 3 of your 4 look tags" when the client used the look matcher.
class _LookMatchNote extends StatelessWidget {
  const _LookMatchNote({required this.artist});
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    final tags = context.select<DiscoverProvider, List<String>>((d) => d.lookTags);
    if (tags.isEmpty) return const SizedBox.shrink();
    final matched = tags.where(artist.styleTags.contains).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            const Icon(Icons.auto_awesome, color: ZColors.rose),
            const SizedBox(width: 10),
            Expanded(
              child: Text(matched.isEmpty
                  ? context.tr('Not matched with your look yet', 'مفيش تطابق مع اللوك بتاعك')
                  : context.tr(
                      'Matches ${matched.length} of ${tags.length} tags of your look: ${matched.join(', ')}',
                      'مطابقة ${matched.length} من ${tags.length} تاجز في اللوك: ${matched.join('، ')}')),
            ),
          ]),
        ),
      ),
    );
  }
}

/// GPS + OSRM: how far the artist is and the estimated travel fee.
class _DistanceCard extends StatefulWidget {
  const _DistanceCard({required this.artist});
  final ArtistProfile artist;

  @override
  State<_DistanceCard> createState() => _DistanceCardState();
}

class _DistanceCardState extends State<_DistanceCard> {
  RouteInfo? _route;
  bool _loading = false;

  Future<void> _measure() async {
    setState(() => _loading = true);
    try {
      final me = await LocationService.current();
      final r = await RouteService.drive(
          widget.artist.lat!, widget.artist.lng!, me.latitude, me.longitude);
      if (mounted) setState(() => _route = r);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.artist;
    if (a.lat == null || a.lng == null) return const SizedBox.shrink();
    final r = _route;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.route_outlined),
          title: Text(r == null
              ? context.tr('How far is she from me?', 'هي بعيدة عني قد إيه؟')
              : context.tr('${r.km} km · about ${r.minutes} min by car',
                  '${r.km} كم · حوالي ${r.minutes} دقيقة بالعربية')),
          subtitle: r == null
              ? Text(context.tr('Uses your GPS and live road routes', 'بنستخدم الـ GPS وخريطة الطرق'))
              : Text(context.tr(
                  'Estimated travel fee: ${egp(Pricing.travelFee(a.travelFee, r.km))}${r.estimated ? ' (approx.)' : ''}',
                  'مصاريف المواصلات المتوقعة: ${egp(Pricing.travelFee(a.travelFee, r.km))}')),
          trailing: _loading
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
              : IconButton(
                  tooltip: context.tr('Measure', 'احسبي'),
                  onPressed: _measure,
                  icon: Icon(r == null ? Icons.my_location : Icons.refresh),
                ),
        ),
      ),
    );
  }
}

/// AI review summary (LLM summarisation), cached per review count.
class _ReviewSummary extends StatefulWidget {
  const _ReviewSummary();

  @override
  State<_ReviewSummary> createState() => _ReviewSummaryState();
}

class _ReviewSummaryState extends State<_ReviewSummary> {
  bool _loading = false;
  String? _error;

  String _key(String uid, int n, bool ar) => 'revsum_${uid}_${n}_${ar ? 'ar' : 'en'}';

  Future<void> _summarize(String uid, List<Review> reviews, bool ar) async {
    final failed = context.trRead('AI summary is not available right now.', 'الملخص مش متاح دلوقتي.');
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final text = await AiService.summarizeReviews(
        [for (final r in reviews.take(30)) '${r.rating}/5: ${r.text}'],
        arabic: ar,
      );
      await LocalStore.cache.put(_key(uid, reviews.length, ar), text);
    } catch (e) {
      _error = failed;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviews = context.watch<Live<List<Review>>>().data ?? const <Review>[];
    final withText = reviews.where((r) => r.text.trim().isNotEmpty).toList();
    if (withText.length < 2) return const SizedBox.shrink();
    final uid = withText.first.artistId;
    final ar = context.isAr;
    final cached = LocalStore.cache.get(_key(uid, withText.length, ar)) as String?;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        color: ZColors.gold.withValues(alpha: 0.08),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.auto_awesome, color: ZColors.gold, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(context.tr('What clients say', 'العميلات بيقولوا إيه'),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                if (cached == null && !_loading)
                  TextButton(
                    onPressed: () => _summarize(uid, withText, ar),
                    child: Text(context.tr('Summarise with AI', 'لخّصي بالذكاء الاصطناعي')),
                  ),
              ]),
              if (_loading) ...[
                const SizedBox(height: 8),
                const Skeleton(height: 12),
                const SizedBox(height: 6),
                const Skeleton(height: 12, width: 180),
              ] else if (cached != null) ...[
                const SizedBox(height: 6),
                Text(cached),
              ] else if (_error != null) ...[
                const SizedBox(height: 6),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ] else
                Text(
                  context.tr('${withText.length} reviews', '${withText.length} تقييم'),
                  style: TextStyle(color: Theme.of(context).hintColor),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Availability extends StatelessWidget {
  const _Availability({required this.artist});
  final ArtistProfile artist;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final ar = context.isAr;
    final t = Theme.of(context);
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 14,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final d = DateTime(today.year, today.month, today.day + i);
          final free = artist.isAvailableOn(d);
          return Container(
            width: 48,
            decoration: BoxDecoration(
              color: free ? ZColors.success.withValues(alpha: 0.1) : t.disabledColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  (ar ? _daysAr : _daysEn)[d.weekday - 1],
                  style: TextStyle(fontSize: 11, color: t.hintColor),
                ),
                Text('${d.day}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      decoration: free ? null : TextDecoration.lineThrough,
                      color: free ? ZColors.success : t.disabledColor,
                    )),
              ],
            ),
          );
        },
      ),
    );
  }
}

const _daysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _daysAr = ['اث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'];

class _PortfolioGrid extends StatelessWidget {
  const _PortfolioGrid();

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<List<PortfolioItem>>>();
    return live.when(
      loading: const Skeleton(height: 120),
      data: (items) {
        if (items.isEmpty) {
          return Text(context.tr('No photos yet', 'مفيش صور لسه'),
              style: TextStyle(color: Theme.of(context).hintColor));
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 140,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemCount: items.length,
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => openPhoto(context, items[i].url, caption: items[i].tags.join(' · ')),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                items[i].url,
                fit: BoxFit.cover,
                loadingBuilder: (_, c, p) => p == null ? c : const Skeleton(height: 140, radius: 12),
                errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black12),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReviewsList extends StatelessWidget {
  const _ReviewsList();

  Future<void> _report(BuildContext context, Review r) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Report this review?', 'تبلّغي عن التقييم ده؟')),
        content: TextField(
          controller: reason,
          maxLength: 120,
          decoration: InputDecoration(labelText: ctx.tr('Why?', 'ليه؟')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('Back', 'رجوع'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('Report', 'بلّغي'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ReviewRepo.report(r.id, context.read<SessionProvider>().uid!,
          reason.text.trim().isEmpty ? 'No reason' : reason.text.trim());
      if (context.mounted) {
        showSnack(context, context.trRead('Thanks – an admin will check it.', 'شكراً – الأدمن هيراجعه.'));
      }
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<List<Review>>>();
    final t = Theme.of(context);
    return live.when(
      loading: const SkeletonList(count: 2, itemHeight: 48),
      data: (reviews) {
        if (reviews.isEmpty) {
          return Text(context.tr('No reviews yet', 'مفيش تقييمات لسه'), style: TextStyle(color: t.hintColor));
        }
        return Column(
          children: [
            for (final r in reviews)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 4, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(r.clientName, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          Stars(rating: r.rating.toDouble()),
                          PopupMenuButton<String>(
                            onSelected: (_) => _report(context, r),
                            itemBuilder: (ctx) => [
                              PopupMenuItem(value: 'report', child: Text(ctx.tr('Report', 'بلّغي'))),
                            ],
                          ),
                        ]),
                        if (r.occasionType != null || r.createdAt != null)
                          Text(
                            [
                              if (r.occasionType != null) OccasionType.byId(r.occasionType).label(context.isAr),
                              if (r.createdAt != null) fmtDay(context, r.createdAt!),
                            ].join(' · '),
                            style: TextStyle(color: t.hintColor, fontSize: 12),
                          ),
                        if (r.text.isNotEmpty)
                          Padding(padding: const EdgeInsets.only(top: 6, right: 10), child: Text(r.text)),
                        if (r.photoUrls.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: SizedBox(
                              height: 72,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  for (final u in r.photoUrls)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(end: 6),
                                      child: GestureDetector(
                                        onTap: () => openPhoto(context, u),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: Image.network(u, width: 72, height: 72, fit: BoxFit.cover),
                                        ),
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
              ),
          ],
        );
      },
    );
  }
}
