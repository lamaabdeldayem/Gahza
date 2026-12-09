import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';

import '../core/constants.dart';
import 'ai_prompts.dart';

class AIService {
  static const requestTimeout = Duration(seconds: 30);
  static const fallbackMessage = 'AI unavailable \u2014 continue without it';

  GenerativeModel _model({Schema? schema}) =>
      FirebaseAI.googleAI().generativeModel(
        model: 'gemini-2.5-flash',
        generationConfig: schema == null
            ? null
            : GenerationConfig(
                responseMimeType: 'application/json',
                responseSchema: schema,
              ),
      );

  Future<String> _send(List<Content> content, {Schema? schema}) async {
    Object? last;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final result = await _model(
          schema: schema,
        ).generateContent(content).timeout(requestTimeout);
        final text = result.text;
        if (text == null || text.trim().isEmpty) {
          throw const FormatException('Empty AI response');
        }
        return text;
      } catch (error) {
        last = error;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      }
    }
    throw Exception('AI request failed: $last');
  }

  Future<String> generateText(String prompt) async {
    try {
      return await _send([Content.text(prompt)]);
    } catch (_) {
      throw Exception(fallbackMessage);
    }
  }

  Map<String, dynamic> _json(String value) {
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid AI JSON');
    }
    return decoded;
  }

  Future<Map<String, dynamic>?> analyzeImage(Uint8List bytes) async {
    try {
      final schema = Schema.object(
        properties: {
          'tags': Schema.array(items: Schema.string()),
          'description': Schema.string(),
          'occasions': Schema.array(items: Schema.string()),
          'estimatedDurationMin': Schema.integer(),
        },
      );
      final data = _json(
        await _send([
          Content.multi([
            TextPart(AIPrompts.analyzeLook),
            InlineDataPart('image/jpeg', bytes),
          ]),
        ], schema: schema),
      );
      if (data['tags'] is! List ||
          data['description'] is! String ||
          data['occasions'] is! List ||
          data['estimatedDurationMin'] is! int) {
        throw const FormatException('Invalid look response');
      }
      return {
        'tags': StyleTags.validateTags(
          (data['tags'] as List).whereType<String>().toList(),
        ),
        'description': data['description'],
        'occasions': (data['occasions'] as List).whereType<String>().toList(),
        'estimatedDurationMin': data['estimatedDurationMin'],
      };
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> generateBookingBriefData(String input) async {
    try {
      final schema = Schema.object(
        properties: {
          'tags': Schema.array(items: Schema.string()),
          'summary': Schema.string(),
          'estDurationMin': Schema.integer(),
        },
      );
      final data = _json(
        await _send([
          Content.text(AIPrompts.bookingBrief(_redact(input))),
        ], schema: schema),
      );
      if (data['tags'] is! List ||
          data['summary'] is! String ||
          data['estDurationMin'] is! int) {
        throw const FormatException('Invalid brief');
      }
      final summary = (data['summary'] as String).trim();
      return {
        'tags': StyleTags.validateTags(
          (data['tags'] as List).whereType<String>().toList(),
        ),
        'summary': summary.length > 500 ? summary.substring(0, 500) : summary,
        'estDurationMin': data['estDurationMin'],
      };
    } catch (_) {
      return null;
    }
  }

  Future<String?> summarizeReviews(String reviews) async {
    if (reviews.trim().isEmpty) return 'No reviews available yet.';
    try {
      final schema = Schema.object(properties: {'summary': Schema.string()});
      final data = _json(
        await _send([
          Content.text(AIPrompts.reviewSummary(_redact(reviews))),
        ], schema: schema),
      );
      final value = data['summary'];
      if (value is! String || value.trim().isEmpty) return null;
      final summary = value.trim();
      return summary.length > 500 ? summary.substring(0, 500) : summary;
    } catch (_) {
      return null;
    }
  }

  String _redact(String value) => value
      .replaceAll(RegExp(r'[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}'), '[redacted email]')
      .replaceAll(
        RegExp(r'(?<!\d)\+?\d[\d ()-]{7,}\d(?!\d)'),
        '[redacted phone]',
      )
      .trim();
}
