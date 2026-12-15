# Demo data seeder

This tool fills the Firebase project `zaffa-2c311` with fake data:

- 14 artists and 25 clients.
- 74 bookings that cover every status.
- 40 reviews, plus chats on some bookings.

Every document id starts with `seed_`, and `cleanup.js` removes all of them again. The script uses a fixed random seed, and running it again overwrites the same documents.

## Setup (once)

```sh
npm ci --prefix functions                # firebase-admin is loaded from functions/node_modules
gcloud auth application-default login    # Application Default Credentials
```

## Run

```sh
node tool/seed/seed.js --dry-run              # no network: counts, self-check, one sample of each doc
node tool/seed/seed.js --yes                  # write to zaffa-2c311
node tool/seed/seed.js --yes --with-auth      # also create 2 demo logins (below)
```

If you leave out `--yes`, the script only prints what it would write. `--dump` prints every document as JSON.

The `--with-auth` flag creates these demo logins, each with full profiles and several bookings:

- `demo.artist@gahza.test`
- `demo.client@gahza.test`

Both use the password `Gahza2026!`.

The deployed Cloud Functions react to the new documents:

- The review trigger recomputes ratings to the same values and asks Gemini for a review summary.
- Seed accounts have no push tokens, so nobody gets a notification.

## Clean up

```sh
node tool/seed/cleanup.js         # list what would be deleted
node tool/seed/cleanup.js --yes   # delete seed_ docs (with subcollections), seed_ auth users, Storage seed/
```

Cleanup does not delete documents that the demo accounts later create in the app with auto ids. It lists them instead.

## Emulator test

```sh
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  node tool/seed/seed.js --with-auth --project demo-zaffa
```
