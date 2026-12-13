// lib/providers/discover_provider.dart
//
// Provider for the client's search filters and the AI look matcher
// (requirement D: "Provider for auth, bookings and filters").
// The look the client analysed is kept here, so the booking form can reuse
// the same reference photo and tags without asking again.
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../core/artist_filters.dart';
import '../services/ai_service.dart';

class DiscoverProvider extends ChangeNotifier {
  ArtistFilters _filters = const ArtistFilters();
  ArtistFilters get filters => _filters;

  void setFilters(ArtistFilters f) {
    _filters = f;
    notifyListeners();
  }

  void setQuery(String q) {
    if (q == _filters.query) return;
    _filters = _filters.copyWith(query: q);
    notifyListeners();
  }

  void clearFilters() {
    _filters = _filters.cleared();
    notifyListeners();
  }

  // ----------------------------------------------------------- look matcher
  XFile? _lookPhoto;
  LookAnalysis? _look;
  bool _analyzing = false;
  Object? _lookError;

  XFile? get lookPhoto => _lookPhoto;
  LookAnalysis? get look => _look;
  bool get analyzing => _analyzing;
  Object? get lookError => _lookError;
  List<String> get lookTags => _look?.tags ?? const [];

  /// Sends the photo to Gemini and stores the style tags it found.
  Future<void> analyze(XFile photo) async {
    _lookPhoto = photo;
    _look = null;
    _lookError = null;
    _analyzing = true;
    notifyListeners();
    try {
      _look = await AiService.tagLook(await photo.readAsBytes());
    } catch (e) {
      _lookError = e;
    } finally {
      _analyzing = false;
      notifyListeners();
    }
  }

  /// The client edits the AI's tags by hand.
  void setLookTags(List<String> tags) {
    _look = LookAnalysis(isLook: true, tags: tags, description: _look?.description ?? '');
    notifyListeners();
  }

  void clearLook() {
    _lookPhoto = null;
    _look = null;
    _lookError = null;
    notifyListeners();
  }
}
