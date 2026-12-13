import 'dart:async';
import 'dart:convert';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import 'ai_prompts.dart';
import 'ai_firebase_app.dart';

class AIService {
  static const requestTimeout = Duration(seconds: 30);
  static const fallbackMessage = 'AI unavailable \u2014 continue without it';
  static const modelName = 'gemini-3.5-flash-lite';

  GenerativeModel _model(FirebaseApp app, {Schema? schema}) =>
      _createModel(app, schema: schema);

  GenerativeModel _createModel(FirebaseApp app, {Schema? schema}) {
    if (kDebugMode) {
      debugPrint(
        '[Gemini] creating model=$modelName project=${app.options.projectId} '
        'app=${app.options.appId} structured=${schema != null}',
      );
    }
    return FirebaseAI.googleAI(app: app).generativeModel(
      model: modelName,
      generationConfig: schema == null
          ? null
          : GenerationConfig(
              responseMimeType: 'application/json',
              responseSchema: schema,
            ),
    );
  }

  Future<String> _send(List<Content> content, {Schema? schema}) async {
    Object? last;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final app = await AiFirebaseApp.initialize();
        if (app == null) {
          throw StateError('Secondary Firebase AI app is unavailable');
        }
        if (kDebugMode) {
          debugPrint('[Gemini] request attempt=${attempt + 1}/2');
        }
        final result = await _model(
          app,
          schema: schema,
        ).generateContent(content).timeout(requestTimeout);
        final text = result.text;
        if (text == null || text.trim().isEmpty) {
          throw const FormatException('Empty AI response');
        }
        if (kDebugMode) {
          debugPrint('[Gemini] response received characters=${text.length}');
        }
        return text;
      } catch (error) {
        last = error;
        _logFailure('request attempt=${attempt + 1}', error);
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
    } catch (error) {
      _logFailure('generateText fallback', error);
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
    } catch (error) {
      _logFailure('analyzeImage fallback', error);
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
    } catch (error) {
      _logFailure('generateBookingBriefData fallback', error);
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
    } catch (error) {
      _logFailure('summarizeReviews fallback', error);
      return null;
    }
  }

  void _logFailure(String operation, Object error) {
    if (!kDebugMode) return;

    final details = switch (error) {
      FirebaseAIException(:final message) =>
        'FirebaseAIException message=${_sanitize(message)}',
      FirebaseException(:final code, :final message, :final plugin) =>
        'FirebaseException plugin=$plugin code=$code message=${_sanitize(message ?? 'no message')}',
      TimeoutException(:final message) =>
        'TimeoutException message=${_sanitize(message ?? 'request timeout')}',
      FormatException(:final message) =>
        'FormatException message=${_sanitize(message)}',
      _ => '${error.runtimeType} message=${_sanitize(error.toString())}',
    };
    debugPrint(
      '[Gemini] failure operation=$operation code=${_errorCode(error)} $details',
    );
  }

  String _errorCode(Object error) {
    if (error case FirebaseException(:final code)) return code;
    final message = error is FirebaseAIException
        ? error.message
        : error.toString();
    return RegExp(r'\b[A-Z][A-Z0-9_]{2,}\b').firstMatch(message)?.group(0) ??
        'unknown';
  }

  String _sanitize(String value) => value
      .replaceAll(RegExp(r'AIza[\w-]{20,}'), '[redacted-api-key]')
      .replaceAll(
        RegExp(r'Bearer\s+\S+', caseSensitive: false),
        'Bearer [redacted]',
      )
      .replaceAll(
        RegExp(r'(token|key|api_key)=([^\s&]+)', caseSensitive: false),
        r'\1=[redacted]',
      )
      .replaceAll(RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]+'), '[redacted-token]');

  String _redact(String value) => value
      .replaceAll(RegExp(r'[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}'), '[redacted email]')
      .replaceAll(
        RegExp(r'(?<!\d)\+?\d[\d ()-]{7,}\d(?!\d)'),
        '[redacted phone]',
      )
      .trim();
}
