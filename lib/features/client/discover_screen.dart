// lib/features/client/discover_screen.dart
//
// Client home: search + filters (occasion, style, price, area, rating,
// available date) over the live list of artists, and the entry to the AI
// look matcher. The artists come from ClientScope's StreamProvider; the
// filters live in DiscoverProvider.
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/artist_filters.dart';
import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../providers/discover_provider.dart';
import '../../providers/session_provider.dart';
import '../common/booking_widgets.dart';
import 'artist_card.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  late final _search = TextEditingController(text: context.read<DiscoverProvider>().filters.query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<Live<List<ArtistProfile>>>();
    final filters = context.watch<DiscoverProvider>().filters;
    final name = context.select<SessionProvider, String>((s) => s.user?.name ?? '');
    final first = name.split(' ').first;
    final ar = context.isAr;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: context.read<DiscoverProvider>().setQuery,
            decoration: InputDecoration(
              hintText: context.tr('Search artists, areas, styles…', 'دوري على أرتست، منطقة، ستايل…'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: context.tr('Clear', 'مسح'),
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        context.read<DiscoverProvider>().setQuery('');
                      },
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const _LookMatchBanner(),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Badge(
                isLabelVisible: filters.activeCount > 0,
                label: Text('${filters.activeCount}'),
                child: ActionChip(
                  avatar: const Icon(Icons.tune, size: 18),
                  label: Text(context.tr('Filters', 'فلاتر')),
                  onPressed: () => showFilterSheet(context),
                ),
              ),
              const SizedBox(width: 8),
              for (final o in OccasionType.all.take(5)) ...[
                FilterChip(
                  label: Text('${o.emoji} ${o.label(ar)}'),
                  selected: filters.occasion == o.id,
                  onSelected: (on) => context.read<DiscoverProvider>().setFilters(
                      filters.copyWith(occasion: () => on ? o.id : null)),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(first.isEmpty
            ? context.tr('Discover', 'اكتشفي')
            : context.tr('Hi $first 💕', 'أهلاً $first 💕')),
      ),
      body: live.when(
        loading: Column(children: [header, const Expanded(child: SkeletonList(itemHeight: 120))]),
        data: (all) {
          final list = filters.apply(all);
          if (list.isEmpty) {
            return ListView(
              children: [
                header,
                const SizedBox(height: 24),
                EmptyState(
                  icon: Icons.search_off,
                  title: all.isEmpty
                      ? context.tr('No artists yet', 'مفيش أرتستس لسه')
                      : context.tr('No artist matches', 'مفيش أرتست مطابقة'),
                  message: all.isEmpty
                      ? context.tr('Artists appear here once they add their services.',
                          'الأرتستس بيظهروا هنا أول ما يضيفوا خدماتهم.')
                      : context.tr('Try fewer filters or another search.',
                          'جربي فلاتر أقل أو كلمة تانية.'),
                  action: filters.activeCount == 0 && filters.query.isEmpty
                      ? null
                      : OutlinedButton(
                          onPressed: () {
                            _search.clear();
                            context.read<DiscoverProvider>()
                              ..setQuery('')
                              ..clearFilters();
                          },
                          child: Text(context.tr('Clear filters', 'امسحي الفلاتر')),
                        ),
                ),
              ],
            );
          }
          return ResponsiveCards(
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text(
                    context.tr('${list.length} artists', '${list.length} أرتست'),
                    style: TextStyle(color: Theme.of(context).hintColor),
                  ),
                ),
              ],
            ),
            itemCount: list.length,
            itemBuilder: (_, i) => ArtistCard(artist: list[i]),
          );
        },
      ),
    );
  }
}

/// "Find artists who can do this look" – opens the AI look matcher.
class _LookMatchBanner extends StatelessWidget {
  const _LookMatchBanner();

  @override
  Widget build(BuildContext context) {
    final hasLook = context.select<DiscoverProvider, bool>((d) => d.lookTags.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF4A1D4E), Color(0xFFB5446E)]),
          ),
          child: InkWell(
            onTap: () => context.push('/client/discover/look'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.white24,
                    child: Icon(Icons.auto_awesome, color: Colors.white),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasLook
                              ? context.tr('See your look matches', 'شوفي الأرتستس المناسبين لِلوك')
                              : context.tr('Match my dream look', 'دوري على اللوك اللي في بالي'),
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.tr('Upload a photo – AI finds artists who do that style',
                              'ارفعي صورة – الذكاء الاصطناعي يلاقي الأرتستس اللي بيعملوا الستايل ده'),
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet with every filter. Applies on "Show results".
Future<void> showFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<DiscoverProvider>(),
      child: const _FilterSheet(),
    ),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet();

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late ArtistFilters _f = context.read<DiscoverProvider>().filters;

  @override
  Widget build(BuildContext context) {
    final ar = context.isAr;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(context.tr('Filters', 'فلاتر'),
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _f = _f.cleared()),
                      child: Text(context.tr('Reset', 'إعادة')),
                    ),
                  ],
                ),
                SectionTitle(context.tr('Sort by', 'رتبي حسب')),
                Wrap(spacing: 8, children: [
                  for (final s in ArtistSort.values)
                    ChoiceChip(
                      label: Text(switch (s) {
                        ArtistSort.recommended => context.tr('Recommended', 'المقترح'),
                        ArtistSort.rating => context.tr('Top rated', 'الأعلى تقييم'),
                        ArtistSort.priceLow => context.tr('Price ↑', 'السعر ↑'),
                        ArtistSort.priceHigh => context.tr('Price ↓', 'السعر ↓'),
                      }),
                      selected: _f.sort == s,
                      onSelected: (_) => setState(() => _f = _f.copyWith(sort: s)),
                    ),
                ]),
                SectionTitle(context.tr('Available on', 'فاضية يوم')),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(_f.date == null
                      ? context.tr('Any day', 'أي يوم')
                      : fmtDay(context, _f.date!)),
                  onPressed: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(
                      context: context,
                      firstDate: now,
                      lastDate: now.add(const Duration(days: 365)),
                      initialDate: _f.date ?? now,
                    );
                    if (d != null) setState(() => _f = _f.copyWith(date: () => d));
                  },
                ),
                if (_f.date != null)
                  TextButton(
                    onPressed: () => setState(() => _f = _f.copyWith(date: () => null)),
                    child: Text(context.tr('Any day', 'أي يوم')),
                  ),
                SectionTitle(context.tr('Occasion', 'المناسبة')),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final o in OccasionType.all)
                    ChoiceChip(
                      label: Text('${o.emoji} ${o.label(ar)}'),
                      selected: _f.occasion == o.id,
                      onSelected: (on) =>
                          setState(() => _f = _f.copyWith(occasion: () => on ? o.id : null)),
                    ),
                ]),
                SectionTitle(context.tr('Area', 'المنطقة')),
                DropdownButtonFormField<String?>(
                  initialValue: _f.area,
                  isExpanded: true,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.place_outlined)),
                  items: [
                    DropdownMenuItem(value: null, child: Text(context.tr('Any area', 'أي منطقة'))),
                    for (final a in Areas.all) DropdownMenuItem(value: a, child: Text(a)),
                  ],
                  onChanged: (v) => setState(() => _f = _f.copyWith(area: () => v)),
                ),
                SectionTitle(
                  context.tr('Starting price up to', 'السعر يبدأ لحد'),
                  trailing: Text(_f.maxPrice == null
                      ? context.tr('Any', 'أي سعر')
                      : egp(_f.maxPrice!)),
                ),
                Slider(
                  min: 500,
                  max: 10000,
                  divisions: 19,
                  value: _f.maxPrice ?? 10000,
                  label: egp(_f.maxPrice ?? 10000),
                  onChanged: (v) =>
                      setState(() => _f = _f.copyWith(maxPrice: () => v >= 10000 ? null : v)),
                ),
                SectionTitle(context.tr('Rating', 'التقييم')),
                Wrap(spacing: 8, children: [
                  for (final r in [0.0, 3.5, 4.0, 4.5])
                    ChoiceChip(
                      label: Text(r == 0 ? context.tr('Any', 'أي') : '$r★+'),
                      selected: _f.minRating == r,
                      onSelected: (_) => setState(() => _f = _f.copyWith(minRating: r)),
                    ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('Verified artists only', 'الأرتستس الموثّقين بس')),
                  value: _f.verifiedOnly,
                  onChanged: (v) => setState(() => _f = _f.copyWith(verifiedOnly: v)),
                ),
                SectionTitle(context.tr('Style', 'الستايل')),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final s in StyleTags.all)
                    ChoiceChip(
                      label: Text(s),
                      selected: _f.style == s,
                      onSelected: (on) => setState(() => _f = _f.copyWith(style: () => on ? s : null)),
                    ),
                ]),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    context.read<DiscoverProvider>().setFilters(_f);
                    Navigator.pop(context);
                  },
                  child: Text(context.tr('Show results', 'اعرضي النتايج')),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
