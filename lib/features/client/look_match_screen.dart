// lib/features/client/look_match_screen.dart
//
// AI look matcher (requirement F, core feature) at /match. The client uploads
// a reference photo (e.g. a Pinterest screenshot); Gemini returns style tags
// from the closed vocabulary; LookMatcher ranks artists whose AI-tagged
// portfolios share those tags. The client can fix the tags by hand.
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/l10n.dart';
import '../../core/live_data.dart';
import '../../core/look_matcher.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/artist.dart';
import '../../repositories/artist_repository.dart';
import '../../services/ai_service.dart';
import '../common/photo_picker.dart';
import 'artist_widgets.dart';

class LookMatchScreen extends StatefulWidget {
  const LookMatchScreen({super.key});

  @override
  State<LookMatchScreen> createState() => _LookMatchScreenState();
}

class _LookMatchScreenState extends State<LookMatchScreen> {
  XFile? _photo;
  LookAnalysis? _look;
  List<String> _tags = const [];
  bool _analyzing = false;
  Object? _error;
  int _attempt = 0;

  Future<void> _pick() async {
    final file = await pickPhoto(context, maxWidth: 1200);
    if (file == null || !mounted) return;
    await _analyze(file);
  }

  Future<void> _analyze(XFile file) async {
    setState(() {
      _photo = file;
      _look = null;
      _tags = const [];
      _error = null;
      _analyzing = true;
    });
    try {
      final bytes = await file.readAsBytes();
      final look = await AiService.tagLook(bytes, mimeType: file.mimeType ?? 'image/jpeg');
      if (!mounted || _photo != file) return;
      setState(() {
        _look = look;
        _tags = look.tags;
      });
    } catch (e) {
      debugPrint('Look tagging failed: $e');
      if (mounted && _photo == file) setState(() => _error = e);
    } finally {
      if (mounted && _photo == file) setState(() => _analyzing = false);
    }
  }

  void _clear() => setState(() {
        _photo = null;
        _look = null;
        _tags = const [];
        _error = null;
      });

  Future<void> _editTags() async {
    final picked = {..._tags};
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
                    style: ZType.ui(size: 18, weight: FontWeight.w800)),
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
    if (result != null && mounted) setState(() => _tags = result);
  }

  @override
  Widget build(BuildContext context) {
    return StreamProvider<LiveData<List<ArtistProfile>>>(
      key: ValueKey(_attempt),
      create: (_) => ArtistRepository.watchArtists().asLive(),
      initialData: const LiveData.loading(),
      catchError: (_, e) => LiveData.failed(e),
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('Match my look', 'طابقي اللوك')),
          actions: [
            if (_photo != null)
              IconButton(
                tooltip: context.tr('Start over', 'من الأول'),
                icon: const Icon(Icons.restart_alt),
                onPressed: _analyzing ? null : _clear,
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _photo == null ? _intro(context) : Builder(builder: _result),
          ),
        ),
      ),
    );
  }

  Widget _intro(BuildContext context) => EmptyState(
        icon: Icons.auto_awesome,
        title: context.tr('Show us the look you dream of', 'ورّينا اللوك اللي بتحلمي بيه'),
        message: context.tr(
          'Upload a photo of a makeup look or hairstyle you love. Our AI reads the style '
              '(soft glam, winged liner, low bun…) and finds artists whose work matches it.',
          'ارفعي صورة لميكب أو تسريحة عاجباكي. الذكاء الاصطناعي هيفهم الستايل '
              '(سوفت جلام، آيلاينر، كعكة…) ويلاقيلك الأرتستس اللي شغلهم شبهه.',
        ),
        action: FilledButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(context.tr('Upload a look', 'ارفعي صورة')),
        ),
      );

  Widget _result(BuildContext context) {
    final live = context.watch<LiveData<List<ArtistProfile>>>();
    final top = _LookCard(
      photo: _photo!,
      look: _look,
      tags: _tags,
      analyzing: _analyzing,
      error: _error,
      onRetry: () => _analyze(_photo!),
      onEdit: _editTags,
    );
    final another = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: OutlinedButton.icon(
        onPressed: _analyzing ? null : _pick,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: Text(context.tr('Try another photo', 'جربي صورة تانية')),
      ),
    );

    if (_analyzing || _tags.isEmpty) {
      return ListView(children: [top, if (!_analyzing) another]);
    }

    switch (live.status) {
      case LiveStatus.loading:
        return ListView(children: [top, const SizedBox(height: 300, child: SkeletonList(count: 3))]);
      case LiveStatus.failed:
        return ListView(children: [
          top,
          ErrorState(
            error: live.error ?? 'Unknown error',
            onRetry: () => setState(() => _attempt++),
          ),
        ]);
      case LiveStatus.ready:
        break;
    }

    final matches = LookMatcher.rank(_tags, live.data ?? const []);
    return ListView(
      children: [
        top,
        if (matches.isEmpty)
          EmptyState(
            icon: Icons.sentiment_neutral,
            title: context.tr('No artist has done this look yet', 'مفيش أرتست عملت اللوك ده لسه'),
            message: context.tr('Try removing a tag or uploading another photo.',
                'جربي تشيلي تاج أو ترفعي صورة تانية.'),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(
              context.tr('${matches.length} artists do this style',
                  '${matches.length} أرتست بيعملوا الستايل ده'),
              style: ZType.ui(size: 16, weight: FontWeight.w800),
            ),
          ),
          for (final m in matches) _MatchTile(match: m),
        ],
        another,
      ],
    );
  }
}

class _LookCard extends StatelessWidget {
  const _LookCard({
    required this.photo,
    required this.look,
    required this.tags,
    required this.analyzing,
    required this.error,
    required this.onRetry,
    required this.onEdit,
  });

  final XFile photo;
  final LookAnalysis? look;
  final List<String> tags;
  final bool analyzing;
  final Object? error;
  final VoidCallback onRetry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final Widget info;
    if (analyzing) {
      info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(context.tr('AI is reading your look…', 'بنحلل اللوك…'),
                  style: ZType.ui(size: 14, weight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 14),
          const Skeleton(height: 12),
          const SizedBox(height: 8),
          const Skeleton(height: 12, width: 120),
          const SizedBox(height: 8),
          const Skeleton(height: 24, width: 160),
        ],
      );
    } else if (error != null) {
      info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('The AI could not read this photo', 'مقدرناش نحلل الصورة'),
              style: ZType.ui(size: 14, weight: FontWeight.w700, color: ZColors.danger)),
          const SizedBox(height: 6),
          Text(context.tr('Check your connection, or pick the tags yourself.',
              'اتأكدي من النت، أو اختاري التاجز بنفسك.')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton(onPressed: onRetry, child: Text(context.tr('Retry', 'حاولي تاني'))),
            TextButton(onPressed: onEdit, child: Text(context.tr('Pick tags', 'اختاري تاجز'))),
          ]),
        ],
      );
    } else {
      info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.auto_awesome, size: 18, color: ZColors.rosewood),
            const SizedBox(width: 6),
            Expanded(
              child: Text(context.tr('AI found this look', 'ده اللوك اللي لقيناه'),
                  style: ZType.ui(size: 14, weight: FontWeight.w800)),
            ),
          ]),
          if ((look?.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(look!.description, style: ZType.ui(size: 13, color: t.hintColor)),
          ],
          if (look?.isLook == false)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  context.tr('No makeup or hairstyle found in this photo.',
                      'مفيش ميكب أو تسريحة في الصورة دي.'),
                  style: ZType.ui(size: 13, color: ZColors.danger)),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final tag in tags) _Tag(tag),
            ActionChip(
              avatar: const Icon(Icons.edit, size: 16),
              label: Text(context.tr('Edit', 'تعديل')),
              visualDensity: VisualDensity.compact,
              onPressed: onEdit,
            ),
          ]),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: t.colorScheme.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 120, height: 160, child: PickedImage(photo.path)),
            Expanded(child: Padding(padding: const EdgeInsets.all(12), child: info)),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.tag, {this.small = false});
  final String tag;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 3 : 5),
        decoration: BoxDecoration(
          color: ZColors.blush,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(tag,
            style: ZType.ui(
                size: small ? 11 : 12, weight: FontWeight.w600, color: ZColors.rosewoodDark)),
      );
}

/// Main's artist card plus why it matched: score and the shared tags.
class _MatchTile extends StatelessWidget {
  const _MatchTile({required this.match});
  final LookMatch match;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArtistCard(artist: match.artist),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 8, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(context.tr('${match.score}% match', 'تطابق ${match.score}%'),
                    style: ZType.ui(size: 12.5, weight: FontWeight.w800, color: ZColors.rosewood)),
                for (final t in match.matched) _Tag(t, small: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
