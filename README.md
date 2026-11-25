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
  core/                   theme, constants (occasions, services, style tags), l10n, shared widgets
  models/                 AppUser, ArtistProfile, Booking (+ people, offers), ChatMessage, Review
  providers/              SessionProvider (auth + role), SettingsProvider (Hive)
  services/               AuthService, Db (Firestore refs), StorageService, PushService (FCM), LocalStore (Hive)
  features/
    auth/                 welcome, sign in, sign up, choose role
    common/               role shells, profile + settings
    client/ artist/ admin/ chat/   (next steps)
functions/                Cloud Functions: push on every booking step, chat, rating, day-before reminder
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
| `occasions/{id}` | the client's event: date, location, people & services, reference look |
| `bookings/{id}` | one client ⇄ one artist: status, offers, deposit, QR code, brief |
| `bookings/{id}/messages/{id}` | chat |
| `reviews/{bookingId}` | rating, text, photos, reported/hidden |

Booking workflow: `requested → offered ⇄ countered → confirmed (deposit) → on_the_way → arrived (QR) → completed → review`.

## Build plan

- [x] **Step 1 – Setup**: dependencies, Firebase config, security rules, Cloud Functions, auth with roles, route guards, shells, profile, theme, EN/AR
- [ ] Step 2 – Artist side: profile & services, portfolio upload with AI auto-tagging, availability calendar
- [ ] Step 3 – Client side: discover/search/filter, artist page, multi-step occasion form (Hive drafts), AI look matcher
- [ ] Step 4 – Booking workflow: request → offer/counter → confirm + deposit, live status, QR check-in, chat, reviews
- [ ] Step 5 – Admin, maps/ETA, push polish, tests, report material
