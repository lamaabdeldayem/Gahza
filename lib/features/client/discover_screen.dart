// lib/features/client/discover_screen.dart
//
// Client Home — follows "02 · Home" of the Gahza design canvas.
// Live artists come from a StreamProvider (requirement D); search, occasion,
// area and price filters live in a Provider; the "Your occasion" card streams
// the client's next booking. Skeleton / empty / error states (requirement A).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../services/location_service.dart';
import 'nearby_map_screen.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/gahza_ui.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../models/booking.dart';
import '../../providers/session_provider.dart';
import '../../repositories/artist_repository.dart';
import '../../repositories/booking_repository.dart';
import 'artist_widgets.dart';
import 'discover_filters.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  /// Bumped by "Try again": a new key makes StreamProvider subscribe again.
  int _attempt = 0;

  /// The client's bookings, for the "Your occasion" card. Created once.
  late final Stream<List<Booking>> _bookings =
      BookingRepository.watchClientBookings(context.read<SessionProvider>().uid ?? '');

  @override
  void initState() {
    super.initState();
    // Device location for "Near you" (only if already allowed; no prompt here).
    LocationService.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => DiscoverFilters(),
      child: StreamProvider<LiveData<List<ArtistProfile>>>(
        key: ValueKey(_attempt),
        create: (_) => ArtistRepository.watchArtists().asLive(),
        initialData: const LiveData.loading(),
        catchError: (_, error) => LiveData.failed(error),
        child: _HomeView(bookings: _bookings, onRetry: () => setState(() => _attempt++)),
      ),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView({required this.bookings, required this.onRetry});
  final Stream<List<Booking>> bookings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final filtering = context.select<DiscoverFilters, bool>((f) => f.isActive);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                const _Header(),
                const SizedBox(height: 15),
                const _SearchRow(),
                if (!filtering) ...[
                  const SizedBox(height: 15),
                  _OccasionCard(bookings: bookings),
                ],
                const SizedBox(height: 15),
                const _OccasionChips(),
                if (!filtering) ...[
                  const SizedBox(height: 15),
                  const _AiMatchCard(),
                ],
                const SizedBox(height: 20),
                _ArtistsSection(onRetry: onRetry),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ header
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final name = context.select<SessionProvider, String>((s) => s.user?.name ?? '');
    final first = name.trim().isEmpty ? '' : name.trim().split(RegExp(r'\s+')).first;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? context.tr('Good morning,', 'صباح الخير،')
        : hour < 18
            ? context.tr('Good afternoon,', 'أهلاً،')
            : context.tr('Good evening,', 'مساء الخير،');

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: ZType.ui(size: 13, color: t.hintColor)),
              const SizedBox(height: 2),
              Text(first.isEmpty ? context.tr('Welcome', 'أهلاً بيكي') : first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ZType.display(size: 30, color: t.colorScheme.onSurface)),
            ],
          ),
        ),
        IconButton(
          tooltip: context.tr('Favourites', 'المفضلة'),
          onPressed: () => context.push('/client/favorites'),
          style: IconButton.styleFrom(
            backgroundColor: t.colorScheme.surface,
            fixedSize: const Size(44, 44),
            side: BorderSide(color: t.colorScheme.outlineVariant),
          ),
          icon: const Icon(Icons.favorite_border, size: 20),
        ),
        const SizedBox(width: 10),
        Semantics(
          button: true,
          label: context.tr('Profile', 'حسابي'),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => context.go('/client/profile'),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: ZColors.aubergine, shape: BoxShape.circle),
              child: Text(first.isEmpty ? '?' : first[0].toUpperCase(),
                  style: ZType.display(size: 20, color: ZColors.blushOnDark)),
            ),
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ search
class _SearchRow extends StatelessWidget {
  const _SearchRow();

  @override
  Widget build(BuildContext context) {
    final filters = context.read<DiscoverFilters>();
    final hasQuery = context.select<DiscoverFilters, bool>((f) => f.query.isNotEmpty);
    final sheetActive = context.select<DiscoverFilters, bool>((f) => f.hasSheetFilters);

    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: filters.searchController,
            onChanged: filters.setQuery,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.tr('Artists, looks or areas', 'أرتستات أو لوكات أو مناطق'),
              prefixIcon: const Icon(Icons.search, size: 20),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              suffixIcon: hasQuery
                  ? IconButton(
                      tooltip: context.tr('Clear search', 'امسحي البحث'),
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        filters.searchController.clear();
                        filters.setQuery('');
                      },
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: context.tr('Filters', 'فلاتر'),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => _FilterSheet(filters: filters),
              ),
              style: IconButton.styleFrom(
                backgroundColor: ZColors.isDark ? ZColors.aubergine : ZColors.ink,
                foregroundColor: Colors.white,
                fixedSize: const Size(50, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.tune_rounded, size: 20),
            ),
            if (sheetActive)
              const PositionedDirectional(
                top: 8,
                end: 8,
                child: CircleAvatar(radius: 4, backgroundColor: ZColors.pinkLight),
              ),
          ],
        ),
      ],
    );
  }
}

/// Area + maximum starting price, applied together.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.filters});
  final DiscoverFilters filters;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  static const _anyPrice = 10000.0;
  late String? _area = widget.filters.area;
  late double _price = widget.filters.maxPrice ?? _anyPrice;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('Filters', 'الفلاتر'), style: ZType.display(size: 28, color: t.colorScheme.onSurface)),
            const SizedBox(height: 16),
            Text(context.tr('Area', 'المنطقة'), style: ZType.ui(size: 14, weight: FontWeight.w700)),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in Areas.all)
                      PillChoice(
                        label: a,
                        selected: _area == a,
                        onTap: () => setState(() => _area = _area == a ? null : a),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(context.tr('Starting price up to', 'السعر يبدأ لحد'),
                      style: ZType.ui(size: 14, weight: FontWeight.w700)),
                ),
                Text(_price >= _anyPrice ? context.tr('Any', 'أي سعر') : egp(_price),
                    style: ZType.ui(size: 14, weight: FontWeight.w700, color: ZColors.rosewood)),
              ],
            ),
            Slider(
              value: _price,
              min: 500,
              max: _anyPrice,
              divisions: 19,
              label: _price >= _anyPrice ? context.tr('Any', 'أي سعر') : egp(_price),
              onChanged: (v) => setState(() => _price = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _area = null;
                      _price = _anyPrice;
                    }),
                    child: Text(context.tr('Reset', 'إعادة')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () {
                      widget.filters.setSheetFilters(
                        area: _area,
                        maxPrice: _price >= _anyPrice ? null : _price,
                      );
                      Navigator.of(context).pop();
                    },
                    child: Text(context.tr('Show artists', 'اعرضي الأرتستات')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- occasion card
class _OccasionCard extends StatelessWidget {
  const _OccasionCard({required this.bookings});
  final Stream<List<Booking>> bookings;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Booking>>(
      stream: bookings,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Skeleton(height: 104, radius: 22);
        }
        final today = DateUtils.dateOnly(DateTime.now());
        final upcoming = (snap.data ?? const <Booking>[])
            .where((b) => b.status.isActive && !DateUtils.dateOnly(b.date).isBefore(today))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
        final next = upcoming.isEmpty ? null : upcoming.first;
        final arabic = context.isAr;

        final String title;
        final String subtitle;
        final Widget badge;
        if (next == null) {
          title = context.tr('Plan your occasion', 'خططي لمناسبتك');
          subtitle = context.tr('Pick an artist below and send your first request.',
              'اختاري أرتست تحت وابعتي أول طلب.');
          badge = const Icon(Icons.auto_awesome, color: ZColors.pinkLight, size: 28);
        } else {
          final days = DateUtils.dateOnly(next.date).difference(today).inDays;
          final people = next.people.length;
          title = OccasionType.byId(next.occasionType).label(arabic);
          subtitle = [
            DateFormat('EEE, d MMM').format(next.date),
            context.tr('$people ${people == 1 ? 'person' : 'people'}', '$people أشخاص'),
            if (next.artistName.isNotEmpty) next.artistName,
          ].join(' · ');
          badge = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(days == 0 ? '✦' : '$days', style: ZType.display(size: 30, color: Colors.white)),
              Text(days == 0 ? context.tr('TODAY', 'النهارده') : context.tr('DAYS', 'يوم'),
                  style: ZType.ui(size: 10, weight: FontWeight.w600, color: const Color(0xFFDCCFDD))
                      .copyWith(letterSpacing: 0.6)),
            ],
          );
        }

        return Material(
          color: ZColors.aubergine,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: next == null ? null : () => context.push('/booking/${next.id}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr('YOUR OCCASION', 'مناسبتك'),
                            style: ZType.ui(size: 11, weight: FontWeight.w700, color: ZColors.pinkLight)
                                .copyWith(letterSpacing: 1.4)),
                        const SizedBox(height: 6),
                        Text(title, style: ZType.display(size: 25, color: Colors.white)),
                        const SizedBox(height: 6),
                        Text(subtitle, style: ZType.ui(size: 13, color: const Color(0xFFDCCFDD))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 74,
                    height: 74,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: ZColors.pinkLight.withValues(alpha: 0.55), width: 1.5),
                    ),
                    child: badge,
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

// ----------------------------------------------------------- occasion chips
class _OccasionChips extends StatelessWidget {
  const _OccasionChips();

  @override
  Widget build(BuildContext context) {
    final filters = context.watch<DiscoverFilters>();
    final arabic = context.isAr;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr("What's the occasion?", 'إيه المناسبة؟'),
            style: ZType.ui(size: 15, weight: FontWeight.w700)),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: OccasionType.all.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final o = OccasionType.all[i];
              return PillChoice(
                label: o.label(arabic),
                selected: filters.occasionId == o.id,
                onTap: () => filters.toggleOccasion(o.id),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- AI card
class _AiMatchCard extends StatelessWidget {
  const _AiMatchCard();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ZColors.blush,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => context.go('/match'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset('assets/images/onboarding_2.jpg',
                    width: 56, height: 66, fit: BoxFit.cover, alignment: const Alignment(0, -0.5)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.auto_awesome, size: 14, color: ZColors.rosewoodDark),
                        const SizedBox(width: 6),
                        Text(context.tr('AI LOOK MATCHER', 'مطابقة اللوك بالذكاء الاصطناعي'),
                            style: ZType.ui(size: 11, weight: FontWeight.w700, color: ZColors.rosewoodDark)
                                .copyWith(letterSpacing: 1.2)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(context.tr('Have a look in mind?', 'في دماغك لوك معين؟'),
                        style: ZType.ui(size: 15, weight: FontWeight.w700, color: ZColors.ink)),
                    const SizedBox(height: 2),
                    Text(
                      context.tr("Upload any photo — we'll find artists who've done it before.",
                          'ارفعي أي صورة — وهنلاقيلك أرتستات عملوا زيها قبل كده.'),
                      style: ZType.ui(size: 12.5, color: ZColors.muted).copyWith(height: 1.4),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: ZColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------- artists section
class _ArtistsSection extends StatelessWidget {
  const _ArtistsSection({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveData<List<ArtistProfile>>>();
    final filters = context.watch<DiscoverFilters>();
    final title = ZType.ui(size: 15, weight: FontWeight.w700);

    switch (live.status) {
      case LiveStatus.loading:
        return const Row(
          children: [
            Skeleton(width: 158, height: 148, radius: 18),
            SizedBox(width: 12),
            Skeleton(width: 158, height: 148, radius: 18),
          ],
        );
      case LiveStatus.failed:
        return SizedBox(
          height: 340,
          child: ErrorState(error: live.error ?? 'Unknown error', onRetry: onRetry),
        );
      case LiveStatus.ready:
        final all = live.data ?? const <ArtistProfile>[];

        if (filters.isActive) {
          final results = filters.apply(all);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('${results.length} ${results.length == 1 ? 'artist' : 'artists'}',
                          '${results.length} أرتست'),
                      style: title,
                    ),
                  ),
                  TextButton(
                    onPressed: filters.clear,
                    child: Text(context.tr('Clear filters', 'امسحي الفلاتر')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (results.isEmpty)
                SizedBox(
                  height: 300,
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: context.tr('No artists match', 'مفيش أرتستات مطابقة'),
                    message: context.tr('Try another search, area or price.', 'جربي بحث أو منطقة أو سعر تاني.'),
                  ),
                )
              else
                for (final a in results)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: ArtistCard(artist: a)),
            ],
          );
        }

        if (all.isEmpty) {
          return SizedBox(
            height: 300,
            child: EmptyState(
              icon: Icons.brush_outlined,
              title: context.tr('No artists yet', 'لسه مفيش أرتستات'),
              message: context.tr('Artists appear here once they add their services.',
                  'الأرتستات هيظهروا هنا أول ما يضيفوا خدماتهم.'),
            ),
          );
        }

        final top = all.take(8).toList();
        final carouselHeight = 158 + MediaQuery.textScalerOf(context).scale(74);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _NearYou(all: all, carouselHeight: carouselHeight),
            const SizedBox(height: 22),
            Text(context.tr('Top artists', 'أحسن الأرتستات'), style: title),
            const SizedBox(height: 12),
            SizedBox(
              height: carouselHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: top.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => TopArtistCard(artist: top[i]),
              ),
            ),
            const SizedBox(height: 22),
            Text(context.tr('All artists (${all.length})', 'كل الأرتستات (${all.length})'), style: title),
            const SizedBox(height: 10),
            for (final a in all)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: ArtistCard(artist: a)),
          ],
        );
    }
  }
}

// ---------------------------------------------------------------- near you
/// Artists sorted by distance from this device, with a link to the map.
/// Without location, a card that asks for it.
class _NearYou extends StatefulWidget {
  const _NearYou({required this.all, required this.carouselHeight});
  final List<ArtistProfile> all;
  final double carouselHeight;

  @override
  State<_NearYou> createState() => _NearYouState();
}

class _NearYouState extends State<_NearYou> {
  bool _asking = false;

  Future<void> _turnOn() async {
    setState(() => _asking = true);
    final p = await LocationService.requestAndRefresh();
    if (!mounted) return;
    setState(() => _asking = false);
    if (p == null) {
      showSnack(
        context,
        context.trRead('Location is off. You can turn it on in your phone settings.',
            'الموقع مقفول. تقدري تفتحيه من إعدادات الموبايل.'),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = ZType.ui(size: 15, weight: FontWeight.w700);
    return ValueListenableBuilder(
      valueListenable: LocationService.current,
      builder: (context, here, _) {
        final header = Row(
          children: [
            Expanded(child: Text(context.tr('Near you', 'قريبين منك'), style: title)),
            TextButton.icon(
              onPressed: () => openNearbyMap(context),
              icon: const Icon(Icons.map_outlined, size: 18),
              label: Text(context.tr('Map', 'الخريطة')),
            ),
          ],
        );

        if (here == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              const SizedBox(height: 6),
              GahzaCard(
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: ZColors.blush, shape: BoxShape.circle),
                      child: Icon(Icons.near_me_outlined, color: ZColors.rosewoodDark),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        context.tr('Turn on location to see which artists are closest to you.',
                            'افتحي الموقع عشان تشوفي أقرب الأرتستات ليكي.'),
                        style: ZType.ui(size: 13, color: ZColors.muted).copyWith(height: 1.4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _asking ? null : _turnOn,
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                      child: Text(context.tr('Turn on', 'افتحي')),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        final near = widget.all.where((a) => LocationService.distanceKm(a, here) != null).toList()
          ..sort((a, b) => LocationService.distanceKm(a, here)!.compareTo(LocationService.distanceKm(b, here)!));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 6),
            if (near.isEmpty)
              Text(context.tr('No artists have pinned their studio yet.', 'لسه مفيش أرتستات حددوا مكان الاستوديو.'),
                  style: ZType.ui(size: 13, color: ZColors.muted))
            else
              SizedBox(
                height: widget.carouselHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: near.length.clamp(0, 10),
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => TopArtistCard(artist: near[i]),
                ),
              ),
          ],
        );
      },
    );
  }
}
