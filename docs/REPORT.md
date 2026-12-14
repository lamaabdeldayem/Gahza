# Zaffa – Technical Report

CSEN1114 Mobile Application Development · Winter 2026

Zaffa is a two-sided marketplace for booking freelance makeup artists and
hairstylists for occasions (weddings, engagements, katb ketab, henna nights and
graduations) in Cairo, Giza and Alexandria. One booking can cover a whole
group (bride, mother, bridesmaids), and an AI look matcher connects the
client's dream look to artists whose portfolios show that style.

## 1. Architecture

```
Flutter app ──► Firebase Auth            (email / Google, persistent session)
   │       ──► Cloud Firestore          (all app data, live streams)
   │       ──► Firebase Storage         (photos)
   │       ──► Cloud Function tagLook   (Gemini vision, key kept on the server)
   │       ──► Nominatim (REST)         (GPS position → street address)
   │       ◄── FCM                      (push)
Cloud Functions (Node 22) ── Firestore triggers ──► FCM, artist ratings, reminders
```

| Layer | Contents |
|---|---|
| `models/` | Plain Dart classes with `fromDoc` / `toMap`; `BookingFlow` holds the workflow's allowed transitions |
| `repositories/` | All Firestore reads and writes, grouped by feature: `ArtistRepository`, `BookingRepository`, `ChatRepository`, `ReviewRepository` |
| `services/` | Everything else that does I/O: `AuthService`, `StorageService`, `AiService` (Gemini), `AddressService` (GPS + Nominatim), `PushService` (FCM), `LocalStore` (Hive) |
| `providers/` | `SessionProvider` (auth state, user document, role) and `SettingsProvider` (theme, language) |
| `features/` | Screens grouped by role (client, artist, admin) plus shared booking and chat screens |

**State management.** App state lives in `ChangeNotifier`s: `SessionProvider`
and `SettingsProvider` for the whole app, and `DiscoverFilters` for the search
filters on Discover. Every live Firestore stream is
exposed through a `StreamProvider<LiveData<T>>`. `LiveData` has three states
(loading, ready, failed), so each screen shows a skeleton, the content, or an
error with *Try again* in the same way. Retrying rebuilds the provider with a
new key, which re-subscribes to the stream.

**Navigation.** go_router with `StatefulShellRoute` gives each role its own
tabs, each with its own back stack. The `redirect` guard sends signed-out
users to the auth screens and new accounts to role selection.
`AppRoutes.canAccess` keeps each role in its own area: only clients open
`/match` and `/booking/:id/review`, only artists open the portfolio and
`/booking/:id/scan`. Push notifications deep-link to `/booking/:id` and
`/chat/:id`.

## 2. Data model (Firestore)

| Collection | Key fields | Who writes |
|---|---|---|
| `users/{uid}` | role, name, phone, photoUrl, fcmTokens | the user (role is fixed after sign-up) |
| `artists/{uid}` | services[], areas[], occasions[], travelFee, location, styleTags[], coverUrl, blockedDates[], rating, reviewCount, verified | the artist; Functions (rating); admin (verified) |
| `artists/{uid}/portfolio/{id}` | url, AI tags[], caption | the artist |
| `bookings/{id}` | clientId, artistId, status, people[], place, estimate, offers[], deposit, qrCode, statusTimes | both parties, by workflow step |
| `bookings/{id}/messages/{id}` | senderId, text or imageUrl | both parties |
| `reviews/{bookingId}` | rating, text, photoUrls[], reported, hidden | the client of a completed booking; anyone reports; admin moderates |

Booking documents copy the names and photos of both parties, so lists render
without extra reads. Using the booking id as the review id enforces one
review per booking.

## 3. Booking workflow and security

```
requested ─► offered ◄─► countered ─► confirmed (deposit) ─► on_the_way ─► arrived (QR) ─► completed ─► review
    └─► declined                └──────────► cancelled (client, before "on the way")
```

`firestore.rules` enforces the workflow as well as reads and writes:

- Each party may only make its own transitions (`BookingFlow` mirrors them in
  the app). Only the artist can offer, decline, check in and complete; only
  the client can confirm, counter or cancel. Neither can change `clientId`
  or `artistId`.
- **QR check-in.** When the client confirms, the booking shows a QR code of a
  random 16-character code. On the day the artist taps *I'm on my way*, then
  scans the client's QR with the camera (`mobile_scanner`), or types the code
  printed under it. The app only moves the booking to *arrived* when the code
  matches.
- Artists cannot change their own `rating`, `reviewCount` or `verified`.
  Users cannot change their role or make themselves admin.
- Only the client of a completed booking can review it, once. Any signed-in
  user can report a review; only an admin can hide it or dismiss the report.

The rules have their own test suite (`rules-tests/`), run against the
Firebase emulators.

The Cloud Functions handle everything that needs server trust:

- Push notifications on each status change, chat message and new review,
  plus a scheduled day-before reminder.
- Recomputing an artist's rating and review count whenever a review is
  written or hidden. Clients see the new rating live on the profile.

## 4. API integrations

| API | Used for | Notes |
|---|---|---|
| Gemini API (REST, called from Cloud Functions) | Portfolio auto-tagging and the look matcher (`tagLook`), AI review summary (`onReviewWritten`) | Free-tier key stored as the `GEMINI_API_KEY` Functions secret, never in the app |
| Nominatim `GET /reverse` (REST, `http`) | *Use my current location* in the booking form: the GPS position becomes a street address the client can complete | Keyless. If Nominatim fails, the client types the address |
| FCM | Push notifications, sent by Cloud Functions | Tokens are stored on `users/{uid}` |

No secrets are committed. `firebase_options.dart` and
`google-services.json` contain only public identifiers.

## 5. AI

Both AI features sit inside the booking workflow. Neither is a standalone
chatbot.

1. **Portfolio auto-tagging.** When an artist adds a photo (camera or
   gallery), the upload to Storage and the Gemini call run in parallel. Gemini
   returns JSON constrained by a `responseSchema` whose `tags` field is an
   **enum of 30 style tags** (e.g. "soft glam", "winged liner", "low bun"),
   so the model cannot invent tags. The tags are saved on the photo and merged
   into `artists.styleTags`. If tagging fails, or the photo shows no look, the
   photo is still saved and the artist can tag it by hand.
2. **Look matcher (`/match`).** The client uploads a reference photo (for
   example a Pinterest screenshot) and the same tagging call runs on it.
   `LookMatcher.rank` scores each artist by the share of the look's tags found
   in their portfolio, breaking ties by verified status, rating and number of
   reviews. The client can edit the tags; the results show the match % and the
   shared tags on each artist card.

JSON parsing is defensive (unknown tags are dropped, empty answers throw)
and unit-tested.

## 6. Key decisions

- **One booking per artist.** A group booking (bride + mother + bridesmaids)
  is one booking with a `people[]` list. Each person has their own services
  and time, so the artist prices the whole job at once.
- **Filtering happens on the phone.** One region's freelance catalogue is
  small, so Discover streams the artists once and filters in memory. Filter
  changes are instant and need no composite indexes.
- **Simulated deposit.** Confirming an offer records a deposit on the
  booking. It shows the business model without handling real payments.
- **Offline-friendly.** Firestore caches data. Hive stores the theme and
  language, booking request drafts and favourite artists, so an unfinished
  request and the Favorites tab survive closing the app.
- **Bilingual.** Every string has English and Egyptian Arabic, with RTL
  layout handled by directional widgets.

## 7. Testing

`test/` holds unit tests for:

- the booking flow transitions and booking drafts
- chat logic and notification deep links
- discover filters and navigation guards
- validators and models
- look-match ranking and the QR code check
- the Gemini and Nominatim parsers

`rules-tests/` checks the Firestore and Storage security rules against the
emulators. The README's two-account demo script walks through the whole
workflow on two devices.
