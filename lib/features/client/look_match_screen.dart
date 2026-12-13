// lib/features/client/look_match_screen.dart
//
// AI look matcher (requirement F, core feature). The client uploads a
// reference photo (e.g. a Pinterest screenshot); Gemini returns style tags
// from the closed vocabulary; LookMatcher ranks artists whose AI-tagged
// portfolios share those tags. The client can fix the tags by hand, and the
// look is carried into the booking form.
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live.dart';
import '../../core/look_matcher.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../providers/discover_provider.dart';
import '../common/photo_picker.dart';
import 'artist_card.dart';

class LookMatchScreen extends StatelessWidget {
  const LookMatchScreen({super.key});

  Future<void> _pick(BuildContext context) async {
    final file = await pickPhoto(context, maxWidth: 1200);
    if (file == null || !context.mounted) return;
    await context.read<DiscoverProvider>().analyze(file);
  }

  @override
  Widget build(BuildContext context) {
    final d = context.watch<DiscoverProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Match my look', 'طابقي اللوك')),
        actions: [
          if (d.lookPhoto != null)
            IconButton(
              tooltip: context.tr('Start over', 'من الأول'),
              icon: const Icon(Icons.restart_alt),
              onPressed: d.analyzing ? null : d.clearLook,
            ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: d.lookPhoto == null
            ? _Intro(onPick: () => _pick(context))
            : _Result(onPick: () => _pick(context)),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onPick});
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.auto_awesome,
      title: context.tr('Show us the look you dream of', 'ورّينا اللوك اللي بتحلمي بيه'),
      message: context.tr(
        'Upload a photo of a makeup look or hairstyle you love. Our AI reads the style '
            '(soft glam, winged liner, low bun…) and finds artists whose work matches it.',
        'ارفعي صورة لميكب أو تسريحة عاجباكي. الذكاء الاصطناعي هيفهم الستايل '
            '(سوفت جلام، آيلاينر، كعكة…) ويلاقيلك الأرتستس اللي شغلهم شبهه.',
      ),
      action: FilledButton.icon(
        onPressed: onPick,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: Text(context.tr('Upload a look', 'ارفعي صورة')),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.onPick});
  final VoidCallback onPick;

  Future<void> _editTags(BuildContext context) async {
    final d = context.read<DiscoverProvider>();
    final picked = {...d.lookTags};
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ctx.tr('Edit the style tags', 'عدّلي التاجز'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final t in StyleTags.all)
                        FilterChip(
                          label: Text(t),
                          selected: picked.contains(t),
                          onSelected: (on) => setS(() => on ? picked.add(t) : picked.remove(t)),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, picked.toList()),
                    child: Text(ctx.tr('Done', 'تمام')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null) d.setLookTags(result);
  }

  @override
  Widget build(BuildContext context) {
    final d = context.watch<DiscoverProvider>();
    final artists = context.watch<Live<List<ArtistProfile>>>();
    final t = Theme.of(context);

    final top = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              height: 150,
              child: PickedImage(d.lookPhoto!.path),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: d.analyzing
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const SizedBox(
                                width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(context.tr('AI is reading your look…', 'بنحلل اللوك…'),
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ]),
                          const SizedBox(height: 14),
                          const Skeleton(height: 12),
                          const SizedBox(height: 8),
                          const Skeleton(height: 12, width: 120),
                          const SizedBox(height: 8),
                          const Skeleton(height: 24, width: 160),
                        ],
                      )
                    : d.lookError != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(context.tr('The AI could not read this photo', 'مقدرناش نحلل الصورة'),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700, color: t.colorScheme.error)),
                              const SizedBox(height: 6),
                              Text(context.tr('Check your connection, or pick the tags yourself.',
                                  'اتأكدي من النت، أو اختاري التاجز بنفسك.')),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, children: [
                                OutlinedButton(
                                  onPressed: () => d.analyze(d.lookPhoto!),
                                  child: Text(context.tr('Retry', 'حاولي تاني')),
                                ),
                                TextButton(
                                  onPressed: () => _editTags(context),
                                  child: Text(context.tr('Pick tags', 'اختاري تاجز')),
                                ),
                              ]),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Icon(Icons.auto_awesome, size: 18, color: t.colorScheme.primary),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(context.tr('AI found this look', 'ده اللوك اللي لقيناه'),
                                      style: const TextStyle(fontWeight: FontWeight.w800)),
                                ),
                              ]),
                              if ((d.look?.description ?? '').isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(d.look!.description,
                                    style: TextStyle(color: t.hintColor, fontSize: 13)),
                              ],
                              if (d.look?.isLook == false)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                      context.tr('No makeup or hairstyle found in this photo.',
                                          'مفيش ميكب أو تسريحة في الصورة دي.'),
                                      style: TextStyle(color: t.colorScheme.error, fontSize: 13)),
                                ),
                              const SizedBox(height: 8),
                              Wrap(spacing: 6, runSpacing: 6, children: [
                                for (final tag in d.lookTags) TagPill(tag, highlight: true),
                                ActionChip(
                                  avatar: const Icon(Icons.edit, size: 16),
                                  label: Text(context.tr('Edit', 'تعديل')),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _editTags(context),
                                ),
                              ]),
                            ],
                          ),
              ),
            ),
          ],
        ),
      ),
    );

    if (d.analyzing || d.lookTags.isEmpty) {
      return ListView(children: [
        top,
        if (!d.analyzing)
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              onPressed: onPick,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(context.tr('Try another photo', 'جربي صورة تانية')),
            ),
          ),
      ]);
    }

    return artists.when(
      data: (all) {
        final matches = LookMatcher.rank(d.lookTags, all.where((a) => a.services.isNotEmpty).toList());
        if (matches.isEmpty) {
          return ListView(children: [
            top,
            EmptyState(
              icon: Icons.sentiment_neutral,
              title: context.tr('No artist has done this look yet', 'مفيش أرتست عملت اللوك ده لسه'),
              message: context.tr('Try removing a tag or uploading another photo.',
                  'جربي تشيلي تاج أو ترفعي صورة تانية.'),
            ),
          ]);
        }
        return ResponsiveCards(
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              top,
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  context.tr('${matches.length} artists do this style',
                      '${matches.length} أرتست بيعملوا الستايل ده'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
          ),
          itemCount: matches.length,
          itemBuilder: (_, i) => ArtistCard(
            artist: matches[i].artist,
            matchScore: matches[i].score,
            matchedTags: matches[i].matched,
          ),
        );
      },
    );
  }
}
