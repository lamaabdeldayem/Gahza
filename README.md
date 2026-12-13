# Zaffa 💍
Book makeup artists and hairstylists for your occasion – at home or at the venue.
CSEN 1114 Mobile Application Development project · Flutter + Firebase + Gemini.

> First time? Follow **[SETUP.md](SETUP.md)** (tools → Firebase → run → GitHub).

## Architecture

```
lib/
  main.dart               Firebase + Hive init, providers
  app.dart                MaterialApp.router, theme, EN/AR
  router.dart             go_router + role guards (client / artist / admin)
  core/                   theme, constants (occasions, services, style tags), l10n, shared widgets,
                          pure logic: pricing, look_matcher, artist_filters, payment (unit-tested)
  models/                 AppUser, ArtistProfile, Booking (+ people, offers), ChatMessage, Review
  providers/              SessionProvider (auth + role), SettingsProvider (Hive), DiscoverProvider (filters +
                          AI look), FavoritesProvider (Hive), StreamProvider scopes: ArtistScope, ClientScope, AdminScope
  services/               AuthService, Db (Firestore refs), StorageService, PushService (FCM), LocalStore (Hive),
                          ArtistRepo, BookingRepo (workflow + chat), ReviewRepo, AiService (Gemini),
                          LocationService (GPS), RouteService (REST: OSRM + Nominatim)
  features/
    auth/                 welcome, sign in, sign up, choose role
    common/               role shells, profile + settings, booking widgets, photo picker
    client/               discover + filters, AI look matcher, artist page, 4-step group booking form, bookings, favorites
    artist/               requests inbox + stats, profile editor (services, areas, GPS), portfolio + AI tagging, calendar
    booking/              booking detail (live status, offers, deposit, QR, map, ETA, AI brief), chat, QR scan, review
    admin/                verify artists, moderate reported reviews
functions/                Cloud Functions: push on every booking step, chat, rating, booked days, day-before reminder
firestore.rules           role-based security + booking workflow transitions
storage.rules             photo upload rules
tool/configure_android.dart   one-time Android setup after `flutter create`
```

### Firestore
| Collection | Holds |
|---|---|
| `users/{uid}` | role, name, email, phone, photo, FCM tokens |
| `artists/{uid}` | public profile, services & prices, areas, travel fee, location, style tags, rating, verified, blocked dates |
| `artists/{uid}/portfolio/{id}` | photo URL + AI style tags |
| `occasions/{id}` | the client's event: date, location, people & services, reference look, QR check-in secret (client-only) |
| `bookings/{id}` | one client ⇄ one artist: status, offers, deposit, SHA-256 of the QR secret, AI brief, ETA |
| `bookings/{id}/messages/{id}` | chat |
| `reviews/{bookingId}` | rating, text, photos, reported/hidden |

Booking workflow: `requested → offered ⇄ countered → confirmed (deposit) → on_the_way → arrived (QR) → completed → review`.

## Build plan

- [x] **Step 1 – Setup**: dependencies, Firebase config, security rules, Cloud Functions, auth with roles, route guards, shells, profile, theme, EN/AR
- [x] Step 2 – Artist side: profile & services, portfolio upload with AI auto-tagging, availability calendar
- [x] Step 3 – Client side: discover/search/filter, artist page, multi-step occasion form (Hive drafts), AI look matcher
- [x] Step 4 – Booking workflow: request → offer/counter → confirm + deposit, live status, QR check-in, chat, reviews
- [x] Step 5 – Admin, maps/ETA, push polish, tests, report material ([docs/REPORT.md](docs/REPORT.md))

## How each requirement is covered

| Req. | Where |
|---|---|
| A · UI/UX | Rose/gold design system (`core/theme.dart`), validated forms (sign-up, artist profile, 4-step booking, price, payment, review), skeleton loaders, empty/error states with retry, NavigationRail + grid on tablets, animated status tracker |
| B · Auth | Email + Google, persistent sessions, role at sign-up, editable profile with photo; roles enforced by route guards **and** `firestore.rules` |
| C · Backend | Firestore collections above, Storage for all photos, role-based rules that also enforce the workflow transitions and the QR check-in hash. REST: **OSRM** (driving distance/ETA → travel fee) and **Nominatim** (GPS → address), both keyless |
| D · State | Provider: `SessionProvider`, `SettingsProvider`, `DiscoverProvider` (filters + AI look), `FavoritesProvider`. StreamProvider: booking detail, chat, bookings lists, artist catalogue, portfolio, reviews, admin queues |
| E · Navigation | go_router: role guards, `/artists/:id`, `/client/book/:artistId`, `/booking/:id{,/chat,/scan,/review}`, StatefulShellRoute tabs with their own back stacks |
| F · AI | Gemini (Firebase AI Logic): **look matcher** + **portfolio auto-tagging** (vision, enum JSON schema), **smart booking brief** (summarisation with the reference photo), **review summary** |
| G · Media/device | Camera + gallery (avatar, portfolio, reference look, chat, review photos), **GPS**, **QR** show + scan, OpenStreetMap (flutter_map) |
| H · Push | FCM via Cloud Functions on request, offer, counter, confirm, cancel, on the way, check-in, completed (review prompt), chat, new review, day-before reminder. Foreground banner + tap opens `/booking/:id` |
| I · Local | Hive: theme/language, booking drafts (resume the form), chat drafts, favourite artists (offline), cached AI review summaries |
| J · Multi-user | Request → offer ⇄ counter → confirm + deposit → on the way (ETA) → QR check-in → complete (deposit released) → review → live rating. Chat throughout |

## Testing

```powershell
flutter analyze
flutter test
```
Unit tests cover the pricing rules, look-matcher ranking, search filters, card
checks, booking helpers, the QR hash (must match the rules), the OSRM/Nominatim
parsers and the Gemini JSON parsers (`test/`).

> On Windows, `flutter test` needs the **Desktop development with C++** workload
> of Visual Studio (the `hive_ce_flutter` package compiles a small native
> library for the host). `flutter run` on Android does not need it.

### Quick testing in Chrome

The web build is for fast UI/workflow testing; push notifications are
phone-only, and the QR scanner can use the "type the code" fallback.

```powershell
flutterfire configure --project=zaffa-2c311 --platforms=android,web   # once
flutter run -d chrome
```
Two accounts at once: run it a second time in another browser profile or an
Incognito window (each window has its own sign-in).

Photos load in the browser only after the Storage bucket allows it (once, in
Google Cloud Shell or with the gcloud CLI):
`gcloud storage buckets update gs://zaffa-2c311.firebasestorage.app --cors-file=storage.cors.json`

### Two-account demo script

1. **Artist** (phone A): sign up as artist → Profile → *Artist profile*: bio,
   2+ services, areas, travel fee, *Use GPS* → Portfolio: add 3 photos (watch the
   AI tags appear) → Calendar: block a day.
2. **Admin** (optional): set `role: "admin"` on a user doc → verify the artist.
3. **Client** (phone B): Discover → *Match my dream look* → upload a look →
   the artist ranks with a match % → open her page (*How far is she?* = GPS +
   OSRM) → *Book for my occasion*: occasion, date (blocked days greyed out),
   *Use my current location*, add bride + mother with services and times,
   keep the look → Send. Close the app midway once to show the Hive draft.
4. **A** gets a push → opens the request → reads the AI brief → *Send price*.
5. **B** gets the offer live → *Counter* → **A** *Accept* → **B** *Confirm & pay
   deposit* (test card `4242 4242 4242 4242`, any future MM/YY) → QR appears.
   The day turns gold on A's calendar and disappears from other clients' date picker.
6. Chat both ways (text + photo).
7. **A** *I'm on my way* → **B** sees the ETA → **A** *Scan client's QR*
   (or type the code) → Arrived → *Mark completed*.
8. **B** *Rate & review* with photos → the rating updates live on the artist
   page; with 2+ reviews, *Summarise with AI*.

