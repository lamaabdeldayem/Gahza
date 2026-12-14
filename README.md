# Zaffa 💍
Book makeup artists and hairstylists for your occasion – at home or at the venue.
CSEN 1114 Mobile Application Development project · Flutter + Firebase + Gemini.

> First time? Follow **[SETUP.md](SETUP.md)** (tools → Firebase → run → GitHub).
> Technical report: **[docs/REPORT.md](docs/REPORT.md)**.

## Architecture

```
lib/
  main.dart               Firebase + Hive init, providers
  app.dart                MaterialApp.router, Gahza theme, EN/AR
  router.dart             go_router + role guards (client / artist / admin)
  core/                   app_routes (paths + canAccess), theme + gahza_ui (design system), constants
                          (occasions, services, style tags), l10n, live_data (StreamProvider states),
                          look_matcher, validators, notification routes, shared widgets
  models/                 AppUser, ArtistProfile (+ PortfolioItem), Booking (+ people, offers), BookingFlow,
                          ChatMessage, Review
  providers/              SessionProvider (auth + role), SettingsProvider (Hive)
  repositories/           ArtistRepository (catalogue, portfolio + AI tagging, verification),
                          BookingRepository (workflow), ChatRepository, ReviewRepository (reviews + moderation)
  services/               AuthService, Db (Firestore refs), StorageService, PushService (FCM), LocalStore (Hive),
                          AiService (Gemini), AddressService (GPS + Nominatim REST)
  features/
    auth/                 welcome, sign in, sign up, choose role
    client/               discover + filters, AI look matcher (/match), artist profile, booking request
                          (Hive draft), my bookings, favorites
    artist/               onboarding (services, areas, GPS), requests + reply, calendar, portfolio + AI tagging
    booking/              booking details (live status, offers, deposit, QR), QR scan check-in, review
    chat/                 chats list + booking chat
    admin/                verify artists, moderate reported reviews
    common/               role shells, profile + settings, photo picker
functions/                Cloud Functions: push on every booking step, chat, rating, day-before reminder
firestore.rules           role-based security + booking workflow transitions (tests in rules-tests/)
storage.rules             photo upload rules
```

### Firestore
| Collection | Holds |
|---|---|
| `users/{uid}` | role, name, email, phone, photo, FCM tokens |
| `artists/{uid}` | public profile, services & prices, areas, travel fee, location, style tags, rating, verified, blocked dates, cover photo |
| `artists/{uid}/portfolio/{id}` | photo URL + AI style tags + caption |
| `bookings/{id}` | one client ⇄ one artist: people & services, place, status, offers, deposit, check-in code |
| `bookings/{id}/messages/{id}` | chat |
| `reviews/{bookingId}` | rating, text, photos, reported/hidden |

Booking workflow: `requested → offered ⇄ countered → confirmed (deposit) → on_the_way → arrived (QR) → completed → review`.

## How each requirement is covered

| Req. | Where |
|---|---|
| A · UI/UX | "Gahza" design system (`core/theme.dart`, `core/gahza_ui.dart`), validated forms (`core/validators.dart`), skeleton loaders, empty/error states with retry, EN/AR with RTL |
| B · Auth | Email + Google sign-in, persistent sessions, role chosen at sign-up, editable profile with photo; roles enforced by route guards (`AppRoutes.canAccess`) **and** `firestore.rules` |
| C · Backend | Firestore collections above, Storage for all photos, role-based rules that also enforce the workflow transitions. REST: **Nominatim** `/reverse` (GPS → street address in the booking form, `services/address_service.dart`) |
| D · State | Provider: `SessionProvider`, `SettingsProvider`, `DiscoverFilters`. `StreamProvider<LiveData<…>>` on every live screen: discover, artist profile, bookings, booking details, chat, portfolio, look matcher, admin queues, review |
| E · Navigation | go_router: role guards, `StatefulShellRoute` tabs per role, `/artist/:artistId`, `/booking/:bookingId{,/review,/scan}`, `/chat/:bookingId`, push deep links |
| F · AI | Gemini (free tier) through Cloud Functions: **portfolio auto-tagging** and the **look matcher** (`tagLook`, vision, JSON forced to a closed enum of style tags) and an **AI review summary** on the artist profile. The key is a Functions secret (`GEMINI_API_KEY`), never in the app |
| G · Media/device | Camera + gallery (avatar, portfolio, reference look, chat, review photos), **GPS** (artist base location, client address), **QR** show + scan |
| H · Push | FCM via Cloud Functions on request, offer, counter, confirm, cancel, on the way, check-in, completed, chat, new review, day-before reminder; tap opens the booking |
| I · Local | Hive: theme/language, booking request drafts, favourite artists |
| J · Multi-user | Request → offer ⇄ counter → confirm + deposit → on the way → QR check-in → completed → review → live rating. Chat throughout |

## Testing

```powershell
flutter analyze
flutter test
cd rules-tests; npm install; cd ..   # once
firebase emulators:exec --project demo-zaffa --only firestore,storage "node --test rules-tests/security.test.cjs"
```
Unit tests (`test/`) cover the booking flow, drafts, chat logic, discover
filters, navigation guards, validators, models, the look-matcher ranking, the
QR code check and the Gemini / Nominatim parsers.

> On Windows, `flutter test` needs the **Desktop development with C++** workload
> of Visual Studio (the `hive_ce_flutter` package compiles a small native
> library for the host). `flutter run` on Android does not need it.

### Quick testing in Chrome

The web build is for fast UI/workflow testing; push notifications are
phone-only, and the QR scanner can use the "type the code" fallback.

```powershell
flutter run -d chrome --dart-define=APPCHECK_DEBUG_TOKEN=<your-debug-token>
```
The AI features need an **App Check debug token** (free): Firebase Console →
App Check → Apps → ⋮ on the web app (and the Android app) → *Manage debug
tokens* → *Generate token*. Use the same `--dart-define` for
`flutter run` on Android. Don't commit the token.
Two accounts at once: run it a second time in another browser profile or an
Incognito window (each window has its own sign-in).

Photos load in the browser only after the Storage bucket allows it (once, in
Google Cloud Shell or with the gcloud CLI):
`gcloud storage buckets update gs://zaffa-2c311.firebasestorage.app --cors-file=storage.cors.json`

### Two-account demo script

1. **Artist** (phone A): sign up as artist → onboarding: services, areas,
   travel fee, *Use my current location* → Portfolio tab: add 3 photos (watch
   the AI tags appear) → Calendar: block a day.
2. **Admin** (optional): set `role: "admin"` on a user doc → Artists tab →
   verify the artist.
3. **Client** (phone B): Discover → *Match my look* → upload a look → the
   artist ranks with a match % → open her profile → *Request booking*:
   occasion, date (blocked days greyed out), place (*Use my current location*
   fills the address), people with services and times → Send. Close the app
   midway once to show the Hive draft.
4. **A** gets a push → opens the request → sends a price.
5. **B** gets the offer live → counters → **A** sends a new offer → **B** confirms
   and pays the deposit → the check-in QR appears.
6. Chat both ways (text + photo).
7. **A** *I'm on my way* → *Scan client's QR* (or type the code shown under
   it) → Arrived → *Mark completed*.
8. **B** *Leave a review* with photos → the rating updates live on the artist
   profile. Anyone can report a review → it appears in the admin's Reports tab.
