// lib/core/live_data.dart
//
// What a StreamProvider holds (requirement D): loading, ready with data, or
// failed with an error. Screens switch on [status] to show a skeleton, the
// content, or an error with "Try again".
enum LiveStatus { loading, ready, failed }

class LiveData<T> {
  const LiveData.loading()
      : status = LiveStatus.loading,
        data = null,
        error = null;

  const LiveData.ready(T this.data)
      : status = LiveStatus.ready,
        error = null;

  const LiveData.failed(this.error)
      : status = LiveStatus.failed,
        data = null;

  final LiveStatus status;
  final T? data;
  final Object? error;
}

extension LiveStreamX<T> on Stream<T> {
  /// Wraps every value of a Firestore stream as [LiveData.ready].
  /// Errors are turned into [LiveData.failed] by StreamProvider.catchError.
  Stream<LiveData<T>> asLive() => map((value) => LiveData<T>.ready(value));
}
