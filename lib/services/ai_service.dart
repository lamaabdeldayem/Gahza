// lib/services/ai_service.dart
//
// Gemini style tagging (requirement F), done on the server.
//
// tagLook() sends a makeup / hair photo to the `tagLook` Cloud Function,
// which asks Gemini for style tags from the closed StyleTags vocabulary
// (functions/index.js). The Gemini API key is a Functions secret, so it never
// ships inside the app. The same call powers:
//  * portfolio auto-tagging (artist uploads a photo -> tags saved with it)
//  * the look matcher (client uploads a reference look -> artists ranked by
//    how many tags their portfolio shares with it)
// Gemini's answer is forced to JSON with an enum schema, so it can't invent
// tags; parse() still drops anything unknown.
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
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

  static final _tagLook = FirebaseFunctions.instanceFor(region: 'us-central1')
      .httpsCallable('tagLook', options: HttpsCallableOptions(timeout: const Duration(seconds: 60)));

  /// Classifies the style of a photo. Throws on network / quota errors.
  static Future<LookAnalysis> tagLook(Uint8List jpeg, {String mimeType = 'image/jpeg'}) async {
    final result = await _tagLook.call<Map<String, dynamic>>({
      'image': base64Encode(jpeg),
      'mimeType': mimeType,
    });
    return parse(result.data['text'] as String?);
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
