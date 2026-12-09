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

The reusable price helper is:

```dart
final prices = BookingBriefService.calculatePriceRange(
  services: serviceNamesOrIds,
  artistPrices: artistServices,
  peopleCount: booking.people.length,
);
```

It returns `{min, max, minutes}` and clamps the people count to 1–50. The
booking owner should pass service IDs from `OccasionPerson.serviceIds`, the
booking's `occasionType`, `styleTags`, and non-personal `notes` to
`BookingBriefService.generate`. The method returns `AiBookingBrief`; the
booking screen should persist `toMap()` to `aiBrief` and may mirror
`summary` to `brief`.

## Review summary contract

After a new review is successfully created, call:

```dart
await FirebaseReviewSummaryService().refreshAfterReview(artistId: artistId);
```

Do not call it on every profile view. Artist profile reads should use the stored
`aiReviewSummary` value. The model remains backward-compatible with the older
`reviewSummary` field during migration.

The current repository does not contain a completed client review-submission
screen. The owner of that workflow must invoke the method after the review write
successfully completes; Part 3 does not replace the review UI or booking-status
workflow. The existing rating Cloud Function is separate and currently does not
generate summaries.

The required review hook is:

```dart
try {
  await Db.reviews.doc(bookingId).set(reviewData);
  await FirebaseReviewSummaryService().refreshAfterReview(
    artistId: artistId,
  );
} catch (error) {
  // Preserve the completed review; show a non-blocking summary-refresh error.
}
```

The summary refresh must not prevent a successful review from being stored.
The review owner must provide the real `artistId` and invoke this after the
Firestore write succeeds, not on every profile view.

## Look Matcher location and navigation contract

`ArtistProfile` already reads artist coordinates from the Firestore `location`
GeoPoint. `AppUser` now reads optional client coordinates from either
`location` or legacy `lat`/`lng` fields when those fields already exist; no
fictional coordinates are generated. Call the matcher with:

```dart
matcher.rank(
  requestedTags: tags,
  artists: profiles,
  clientLat: session.user?.lat,
  clientLng: session.user?.lng,
);
```

The score is `0.60 * JaccardTags + 0.25 * ratingScore + 0.15 * distanceScore`.
Distance uses Haversine kilometres and `clamp(1 - km / 50, 0, 1)`. Missing or
invalid coordinates use the neutral `0.5` distance score. The existing
`/artists/:id` route is still a `ComingSoon` placeholder; the artist-detail
owner must replace that route builder before result cards can navigate to a
real profile.

## Privacy and retention decisions

- Look Matcher photos are sent to Gemini for analysis but are not saved to the
  Gahza portfolio by this feature.
- Portfolio photos are intentionally retained in Storage until the artist
  deletes them; deletion removes the Storage object and Firestore document.
- The team must approve the final consent wording, Gemini data-processing
  disclosure, retention period, App Check policy, and whether portfolio reads
  should remain available to all signed-in users.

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

The Storage rules validate image type/size on create and update and authorize
deletion separately for the owning UID. This is required because Storage delete
requests do not contain `request.resource`. The rules are prepared locally but
have not been deployed.
