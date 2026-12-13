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
   │       ──► Firebase AI Logic        (Gemini: vision + text)
   │       ──► OSRM / Nominatim (REST)  (routes, ETA, reverse geocoding)
   │       ◄── FCM                      (push)
Cloud Functions (Node 22) ── Firestore triggers ──► FCM, ratings, booked days
```

The app has four layers:

| Layer | Contents |
|---|---|
| `models/` | Plain Dart classes with `fromDoc` / `toMap` |
| `services/` | All I/O. `Db` (typed collection refs), `AuthService`, `ArtistRepo`, `BookingRepo`, `ReviewRepo`, `StorageService`, `AiService`, `RouteService`, `LocationService`, `PushService`, `LocalStore` (Hive) |
| `providers/` | State. `ChangeNotifier`s for session, settings, search filters and AI look, and favourites. `StreamProvider` scopes that wrap each role's shell |
| `features/` | Screens grouped by role (client, artist, admin) and shared booking screens |

Business rules that don't touch Firebase live in `core/` as pure functions:
pricing, look-match ranking, search filters and card checks. This keeps them
unit-testable.

**State management.** A `StreamProvider<Live<T>>` exposes every live Firestore
stream. `Live` is a three-state value (loading, data, error), and
`Live.when()` renders a skeleton, the content, or an error state with retry,
so every screen handles all three states the same way. Shell-level scopes
share streams across tabs:

- `ClientScope`: the client's bookings and the artist catalogue.
- `ArtistScope`: the artist's profile, portfolio and bookings.
- `AdminScope`: all artists and reported reviews.

Screens with route parameters create their own providers: `/booking/:id`,
its chat, and `/artists/:id`.

**Navigation.** go_router with `StatefulShellRoute` gives each role its own
tabs, each with its own back stack. The `redirect` guard sends signed-out
users to the auth screens and new accounts to role selection, and keeps each
role in its own area. Only clients can open `/booking/:id/review` and only
artists can open `/booking/:id/scan`. Push notifications deep-link to
`/booking/:id`.

## 2. Data model (Firestore)

| Collection | Key fields | Who writes |
|---|---|---|
| `users/{uid}` | role, name, phone, photoUrl, fcmTokens | the user (role is fixed after sign-up) |
| `artists/{uid}` | services[], areas[], occasions[], travelFee, location, styleTags[], tagCounts, blockedDates[], **bookedDates[]**, rating, reviewCount, verified | the artist; Functions (rating, bookedDates); admin (verified) |
| `artists/{uid}/portfolio/{id}` | url, AI tags[], caption | the artist |
| `occasions/{id}` | the client's event: date, location, people[], reference look, **qrCode** (check-in secret) | the client only |
| `bookings/{id}` | clientId, artistId, status, people[], estimate, price, offers[], travelFee, distanceKm, deposit, **qrHash**, brief, ETA, statusTimes | both parties, by workflow step |
| `bookings/{id}/messages/{id}` | senderId, text or imageUrl | both parties |
| `reviews/{bookingId}` | rating, text, photoUrls[], reported, hidden | the client of a completed booking; admin moderates |

Booking documents copy the names and photos of both parties, so lists render
without extra reads. This matters because the security rules stop an artist
from reading the client's `users` document. Using the booking id as the
review id enforces one review per booking.

## 3. Booking workflow and security

```
requested ─► offered ◄─► countered ─► confirmed (deposit) ─► on_the_way ─► arrived (QR) ─► completed ─► review
    └─► declined                └──────────► cancelled (client, until confirmed)
```

`firestore.rules` enforces the workflow as well as reads and writes:

- Each party may only make its own transitions. Only the artist can offer,
  decline or check in, and only the client can confirm, counter or cancel.
  Neither can change `clientId`, `artistId` or `qrHash`.
- **QR check-in cannot be faked.** The secret is stored only on the client's
  `occasions` document, which the artist can't read. The booking stores its
  SHA-256 hash. The `on_the_way → arrived` transition is only accepted if the
  submitted `checkInCode` satisfies
  `hashing.sha256(code).toHexString().lower() == qrHash`. An artist can
  therefore only mark a visit as arrived after scanning the code on the
  client's phone.
- Artists cannot change their own `rating`, `reviewCount`, `verified` or
  `bookedDates`. Users cannot change their role or make themselves admin.
- Only the client of a completed booking can review it, once. Anyone can
  report a review, and only an admin can hide it.

The Cloud Functions handle everything that needs server trust:

- Push notifications on each status change, chat message and new review,
  plus a scheduled day-before reminder.
- Recomputing an artist's rating when reviews are written or hidden.
- Maintaining `bookedDates`, which prevents **double bookings**. A client
  can't read another client's bookings, so the server marks confirmed days
  as unavailable for everyone.

## 4. API integrations

| API | Used for | Notes |
|---|---|---|
| Gemini via Firebase AI Logic | 4 AI features (below) | No API key in the app |
| OSRM `route/v1/driving` (REST) | Distance and drive time between artist and venue → travel fee (`Pricing.travelFee`) and the live "arriving around…" ETA | Keyless. Duration × 1.5 for Cairo traffic. If OSRM fails, falls back to straight-line distance × 1.3 at 30 km/h |
| Nominatim `reverse` (REST) | Turns the client's GPS fix into a street address in the booking form | Keyless, sends a generic User-Agent |
| OpenStreetMap tiles | Venue map on the booking screen (flutter_map) | — |
| FCM | Push notifications (sent by Cloud Functions) | Tokens stored on `users/{uid}`; dead tokens are pruned |

No secrets are committed. `firebase_options.dart` and
`google-services.json` contain only public identifiers.

## 5. AI

All four features sit inside the booking workflow. None of them is a
standalone chatbot.

1. **Portfolio auto-tagging (core).** When an artist uploads a photo, Gemini
   vision returns JSON constrained by a `responseSchema` whose `tags` field is
   an **enum of 30 style tags** (e.g. "soft glam", "winged liner",
   "low bun"). The model therefore cannot invent tags. The tags are stored on
   the photo and aggregated into `artists.styleTags`. If tagging fails, the
   photo is still saved and the artist can tag it by hand.
2. **Look matcher (core).** The client uploads a reference photo and the same
   tagging call runs on it. `LookMatcher.rank` scores each artist by the share
   of the look's tags found in their portfolio, breaking ties by verified
   status, rating and portfolio size. The client can edit the tags, and the
   look carries over into the booking form.
3. **Smart booking brief.** When a request is sent, Gemini receives the
   people, services, times, notes, style tags, the artist's price list and the
   reference photo. It returns a structured brief (look, hair, timeline,
   minutes, a fair price range and a tip), which is saved on the booking for
   the artist. The artist can regenerate it.
4. **Review summary.** An LLM summary of an artist's reviews, in English or
   Egyptian Arabic, cached in Hive per review count so it isn't regenerated
   on every visit.

All JSON parsing is defensive (unknown tags are dropped, empty answers
throw) and unit-tested.

## 6. Key decisions

- **One booking per artist, one occasion per client event.** The occasion
  holds the client-private data, including the QR secret. The booking is the
  shared contract between the two parties. This keeps the rules simple and
  makes the QR hash design possible.
- **Filtering happens on the phone.** One region's freelance catalogue is
  small, so Discover streams all artists once and filters in memory. Filter
  changes are instant and need no composite indexes.
- **Simulated deposit (20%) with a 12% commission.** The deposit is the
  revenue model in action. It is held until the QR check-in and released when
  the booking is completed. The card form validates numbers with a Luhn check
  and charges nothing.
- **Keyless REST services** (OSRM, Nominatim, OSM tiles), so the repository
  holds no API keys.
- **Offline-friendly.** Firestore caches data. Hive stores booking drafts,
  chat drafts, favourites and AI summaries, so the form and the Favorites tab
  work without a connection.
- **Bilingual.** Every string has English and Egyptian Arabic, with RTL
  layout handled by `Directional` widgets.

## 7. Testing

`test/` holds unit tests for:

- the pricing rules (group estimate, travel fee, deposit and commission)
- look-match ranking
- search filters
- card validation
- booking state helpers and ETA
- the QR hash, which must match the format the rules compute
- the OSRM and Nominatim parsers
- the Gemini JSON parsers

The README's two-account demo script walks through the whole workflow,
including the security rules, on two phones.
