# Part 3 teammate integration guide

## Authenticated UID

Use `SessionProvider.uid` for artist-scoped operations. Do not pass IDs from the
temporary project. The repository uses the official paths:

```text
artists/{artistUid}/portfolio/{photoId}
artists/{artistUid}.styleTags
artists/{artistUid}.aiReviewSummary
bookings/{bookingId}.aiBrief
```

## Portfolio contract

Use `PortfolioRepository(artistId: uid)` and its `watchItems`, `upload`,
`updateTags`, `delete`, and `synchronizeStyleTags` methods. Upload callbacks
receive a value from 0.0 to 1.0. Upload retries are limited to two attempts.

`PortfolioItem` remains the official shared model and now supports `url`,
`tags`, `storagePath`, and `occasion`, with compatibility reads for the
temporary `imageUrl` and `aiTags` names.

## Booking brief contract

`BookingBriefService.generate` receives the occasion, people count, requested
services, reference tags, non-personal notes, and the artist's `ServicePrice`
list. Price ranges are calculated in Dart from the artist's own prices.

Persist `AiBookingBrief.toMap()` under `bookings/{id}.aiBrief`. The generated
summary may also be copied to the legacy `brief` field for existing screens.

## Review summary contract

After a new review is successfully created, call:

```dart
await FirebaseReviewSummaryService().refreshAfterReview(artistId: artistId);
```

Do not call it on every profile view. Artist profile reads should use the stored
`aiReviewSummary` value. The model remains backward-compatible with the older
`reviewSummary` field during migration.

## Routes

Temporary and feature routes currently include:

```text
/artist/portfolio
/client/look-matcher
/booking/:id
/part3-test
/part3/review-summary
/part3/gemini-test
```

The `/part3-test` dashboard is temporary and does not replace the official app
home or `main.dart`.

## Dependencies

Part 3 adds:

- `flutter_image_compress`
- `google_mlkit_face_detection`

The official Firebase configuration remains the source of truth. Runtime
testing still requires an authenticated Android device, valid Firebase rules,
Storage access, App Check setup, and a working Firebase AI Logic configuration.
