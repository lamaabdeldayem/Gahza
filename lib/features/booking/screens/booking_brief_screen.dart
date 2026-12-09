import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants.dart';
import '../../../models/artist.dart';
import '../../../models/booking.dart';
import '../../../services/ai_service.dart';
import '../../../services/db.dart';
import '../data/booking_brief.dart';
import '../services/booking_brief_service.dart';

class BookingBriefScreen extends StatefulWidget {
  const BookingBriefScreen({super.key, this.bookingId});
  final String? bookingId;
  @override
  State<BookingBriefScreen> createState() => _BookingBriefScreenState();
}

class _BookingBriefScreenState extends State<BookingBriefScreen> {
  final _occasion = TextEditingController(text: 'Wedding');
  final _services = TextEditingController(
    text: 'Bridal makeup, Bridal hairstyle',
  );
  final _notes = TextEditingController();
  AiBookingBrief? _brief;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _occasion.dispose();
    _services.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Booking? booking;
      ArtistProfile? artist;
      if (widget.bookingId != null) {
        final bookingDoc = await Db.bookings.doc(widget.bookingId).get();
        if (bookingDoc.exists) {
          booking = Booking.fromDoc(bookingDoc);
          final artistDoc = await Db.artists.doc(booking.artistId).get();
          if (artistDoc.exists) artist = ArtistProfile.fromDoc(artistDoc);
        }
      }
      final prices =
          (artist?.services ??
                  ServiceTemplate.all
                      .map(
                        (template) => ArtistService(
                          id: template.id,
                          name: template.en,
                          category: template.category,
                          priceMin: 1000,
                          priceMax: 2500,
                          minutes: template.minutes,
                        ),
                      )
                      .toList())
              .map(
                (service) => ServicePrice(
                  id: service.id,
                  name: service.name,
                  priceMin: service.priceMin,
                  priceMax: service.priceMax,
                  minutes: service.minutes,
                ),
              )
              .toList();
      final services = _services.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final result = await BookingBriefService(AIService()).generate(
        occasion: _occasion.text,
        peopleCount: booking?.people.length ?? 1,
        services: services,
        referenceTags: booking?.styleTags ?? const [],
        artistPrices: prices,
        notes: _notes.text,
      );
      if (widget.bookingId != null) {
        await Db.bookings.doc(widget.bookingId).update({
          'aiBrief': result.toMap(),
          'brief': result.summary,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      if (mounted) setState(() => _brief = result);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = 'Could not generate the brief. ${error.toString()}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Smart Booking Brief')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.bookingId == null
              ? 'Test the brief generator with sample artist prices.'
              : 'Generate and save the brief to this booking.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _occasion,
          decoration: const InputDecoration(labelText: 'Occasion'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _services,
          decoration: const InputDecoration(
            labelText: 'Services (comma separated)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          decoration: const InputDecoration(labelText: 'Non-personal notes'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _generate,
          icon: const Icon(Icons.auto_awesome),
          label: Text(_busy ? 'Generating…' : 'Generate brief'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_brief case final result?)
          Card(
            margin: const EdgeInsets.only(top: 20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.summary,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Estimated duration: ${result.estimatedDurationMin} minutes',
                  ),
                  Text(
                    'Artist price range: ${result.suggestedMin.toStringAsFixed(0)}–${result.suggestedMax.toStringAsFixed(0)} EGP',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: result.tags
                        .map(
                          (tag) =>
                              Chip(label: Text(StyleTags.displayName(tag))),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
