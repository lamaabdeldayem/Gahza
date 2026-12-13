// lib/core/live.dart
//
// Value of a live Firestore stream as seen by the UI (requirement D):
// still loading, has data, or failed. StreamProvider<Live<T>> starts with
// Live.loading() and turns stream errors into Live.error(), so every screen
// can show a skeleton / content / error state.
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'widgets.dart';

class Live<T> {
  const Live.loading()
      : data = null,
        error = null,
        isLoading = true;
  const Live.data(T this.data)
      : error = null,
        isLoading = false;
  const Live.error(Object this.error)
      : data = null,
        isLoading = false;

  final T? data;
  final Object? error;
  final bool isLoading;

  bool get hasData => !isLoading && error == null;

  /// Builds the right state: skeleton while loading, error state, or content.
  Widget when({
    required Widget Function(T data) data,
    Widget? loading,
    VoidCallback? onRetry,
  }) {
    if (isLoading) return loading ?? const SkeletonList();
    if (error != null) return ErrorState(error: error!, onRetry: onRetry);
    return data(this.data as T);
  }
}

extension LiveStream<T> on Stream<T> {
  Stream<Live<T>> live() => map((v) => Live<T>.data(v));
}

/// StreamProvider for a live Firestore stream: starts loading, turns errors
/// into Live.error so screens can show their error state.
/// Pass [child] when it is used on its own rather than in a MultiProvider.
StreamProvider<Live<T>> liveProvider<T>(Stream<T> Function() create, {Widget? child}) =>
    StreamProvider<Live<T>>(
      create: (_) => create().live(),
      initialData: Live<T>.loading(),
      catchError: (_, e) => Live<T>.error(e ?? 'Unknown error'),
      child: child,
    );
