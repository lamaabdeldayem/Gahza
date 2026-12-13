// lib/services/ai_service.dart
//
// Gemini through Firebase AI Logic (requirement F).
//
// tagLook() looks at a makeup / hair photo and returns style tags from the
// closed StyleTags vocabulary. The same call powers:
//  * portfolio auto-tagging (artist uploads a photo -> tags saved with it)
//  * the look matcher (client uploads a reference look -> artists ranked by
//    how many tags their portfolio shares with it)
// The answer is forced to JSON with an enum schema, so it can't invent tags.
//
// bookingBrief() (smart booking brief) and summarizeReviews() (review
// summary on the artist page) are LLM summarisation features.
import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';

class LookAnalysis {
  const LookAnalysis({required this.isLook, required this.tags, this.description = ''});

  /// False when the photo shows no makeup or hairstyle (e.g. a random object).
  final bool isLook;
  final List<String> tags;
  final String description;
}

class AiService {
  AiService._();

  static const model = 'gemini-3.5-flash-lite';

  static final GenerativeModel _tagger = FirebaseAI.googleAI().generativeModel(
    model: model,
    systemInstruction: Content.system(
      'You are a professional bridal makeup artist and hairstylist in Egypt. '
      'You describe makeup looks and hairstyles in photos using only the '
      'allowed style tags.',
    ),
    generationConfig: GenerationConfig(
      temperature: 0.2,
      responseMimeType: 'application/json',
      responseSchema: Schema.object(
        properties: {
          'isLook': Schema.boolean(
            description: 'true if the photo shows a person\'s makeup and/or hairstyle',
          ),
          'tags': Schema.array(
            items: Schema.enumString(enumValues: StyleTags.all),
            description: 'Between 2 and 6 tags that clearly describe the visible makeup and hair',
            maxItems: 6,
          ),
          'description': Schema.string(
            description: 'One short sentence describing the look, max 15 words',
          ),
        },
        propertyOrdering: ['isLook', 'tags', 'description'],
      ),
    ),
  );

  /// Classifies the style of a photo. Throws on network / quota errors.
  static Future<LookAnalysis> tagLook(Uint8List jpeg, {String mimeType = 'image/jpeg'}) async {
    final response = await _tagger.generateContent([
      Content.multi([
        TextPart(
          'Tag the makeup and hairstyle in this photo. Only tag what is '
          'clearly visible. If there is no makeup or hairstyle to describe, '
          'set isLook to false and return an empty tags list.',
        ),
        InlineDataPart(mimeType, jpeg),
      ]),
    ]);
    return parse(response.text);
  }

  // ------------------------------------------------------------------ brief
  static final GenerativeModel _briefer = FirebaseAI.googleAI().generativeModel(
    model: model,
    systemInstruction: Content.system(
      'You are the booking assistant of Zaffa, an Egyptian app that books '
      'freelance makeup artists and hairstylists for occasions. You turn a '
      'client\'s request into a short, practical brief for the artist.',
    ),
    generationConfig: GenerationConfig(
      temperature: 0.3,
      responseMimeType: 'application/json',
      responseSchema: Schema.object(
        properties: {
          'look': Schema.string(description: 'The makeup look wanted, max 20 words'),
          'hair': Schema.string(description: 'The hairstyle wanted and hair notes, max 20 words'),
          'timeline': Schema.string(
              description: 'Suggested order and start time for the people, max 30 words'),
          'minutes': Schema.integer(description: 'Total working minutes needed'),
          'priceMin': Schema.integer(description: 'Fair total price, low end, EGP'),
          'priceMax': Schema.integer(description: 'Fair total price, high end, EGP'),
          'tips': Schema.string(description: 'One practical tip for the artist, max 20 words'),
        },
        propertyOrdering: ['look', 'hair', 'timeline', 'minutes', 'priceMin', 'priceMax', 'tips'],
      ),
    ),
  );

  /// Smart booking brief: summarises the client's request (people, services,
  /// times, notes, style tags and the reference photo) for the artist.
  static Future<String> bookingBrief({
    required String occasion,
    required String date,
    required List<String> people,
    required String notes,
    required List<String> styleTags,
    required String artistPrices,
    Uint8List? referenceJpeg,
  }) async {
    final prompt = StringBuffer()
      ..writeln('Occasion: $occasion on $date')
      ..writeln('People and services:')
      ..writeAll(people.map((p) => '- $p\n'))
      ..writeln('Style tags from the reference photo: '
          '${styleTags.isEmpty ? 'none' : styleTags.join(', ')}')
      ..writeln('Client notes: ${notes.trim().isEmpty ? 'none' : notes.trim()}')
      ..writeln('Artist price list: $artistPrices')
      ..writeln('Write the brief. Base the price on the artist price list.');
    final response = await _briefer.generateContent([
      Content.multi([
        TextPart(prompt.toString()),
        if (referenceJpeg != null) InlineDataPart('image/jpeg', referenceJpeg),
      ]),
    ]);
    return formatBrief(response.text);
  }

  /// Turns the brief JSON into the text stored on the booking.
  @visibleForTesting
  static String formatBrief(String? text) {
    if (text == null || text.trim().isEmpty) {
      throw const FormatException('Empty AI response');
    }
    final j = jsonDecode(text) as Map<String, dynamic>;
    String s(String k) => (j[k] as String? ?? '').trim();
    final lines = <String>[
      if (s('look').isNotEmpty) '💄 Look: ${s('look')}',
      if (s('hair').isNotEmpty) '💇 Hair: ${s('hair')}',
      if (s('timeline').isNotEmpty) '🕒 Plan: ${s('timeline')}',
      if (j['minutes'] is num) '⏱ About ${(j['minutes'] as num).round()} min of work',
      if (j['priceMin'] is num && j['priceMax'] is num)
        '💰 Fair price: EGP ${(j['priceMin'] as num).round()}–${(j['priceMax'] as num).round()}',
      if (s('tips').isNotEmpty) '💡 ${s('tips')}',
    ];
    if (lines.isEmpty) throw const FormatException('Brief had no content');
    return lines.join('\n');
  }

  // --------------------------------------------------------- review summary
  static final GenerativeModel _summarizer = FirebaseAI.googleAI().generativeModel(
    model: model,
    systemInstruction: Content.system(
      'You summarise client reviews of a makeup artist / hairstylist for '
      'other clients. Be fair and specific, mention strengths and any '
      'repeated complaint. Never invent facts.',
    ),
    generationConfig: GenerationConfig(temperature: 0.3, maxOutputTokens: 200),
  );

  /// Two-sentence summary of an artist's reviews, in English or Arabic.
  static Future<String> summarizeReviews(List<String> reviews, {bool arabic = false}) async {
    final response = await _summarizer.generateContent([
      Content.text(
        'Summarise these ${reviews.length} reviews in at most 2 short sentences'
        '${arabic ? ', in Egyptian Arabic' : ''}:\n'
        '${reviews.map((r) => '- $r').join('\n')}',
      ),
    ]);
    final out = response.text?.trim() ?? '';
    if (out.isEmpty) throw const FormatException('Empty AI response');
    return out;
  }

  /// Parses the model's JSON answer; keeps only known tags, no duplicates.
  @visibleForTesting
  static LookAnalysis parse(String? text) {
    if (text == null || text.trim().isEmpty) {
      throw const FormatException('Empty AI response');
    }
    final json = jsonDecode(text) as Map<String, dynamic>;
    final tags = <String>{
      for (final t in (json['tags'] as List? ?? const []))
        if (StyleTags.all.contains(t)) t as String,
    }.toList();
    return LookAnalysis(
      isLook: (json['isLook'] as bool?) ?? tags.isNotEmpty,
      tags: tags,
      description: (json['description'] as String?) ?? '',
    );
  }
}
