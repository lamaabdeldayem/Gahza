# Part 3 integration progress

Updated: 2026-12-14

This document describes the integration into the official Zaffa/Gahza project on
`feature/part3-ai-portfolio`. It records the production deployment of the
review-summary Function, while distinguishing deployment verification from
live end-to-end review submission, profile, App Check, ML Kit, Storage, and
Android verification.

| Requirement | Status | Evidence and remaining verification |
|---|---|---|
| P3-01 AI service | Integrated; runtime pending | Firebase AI Logic service, structured schemas, 30-second timeout, one retry, validation, and exact fallback text are in `lib/services/ai_service.dart`. |
| P3-02 style taxonomy | Integrated | Official `StyleTags` vocabulary is used by prompts, validation, portfolio tags, and matching. Team should approve the final vocabulary. |
| P3-03 portfolio upload | Integrated in UI/repository; runtime pending | Artist route supports multi-select, compression, per-file progress, retry action, Storage upload, Firestore live stream, and deletion. Shared Firebase rules have not been deployed or tested. |
| P3-04 portfolio auto-tagging | Integrated; runtime pending | ML Kit check precedes Gemini analysis; AI tags and occasion are saved; artist `styleTags` is recomputed after upload, edit, and delete. |
| P3-05 Look Matcher | Fully implemented; Android/Firebase runtime pending | Client route performs consent, face validation, AI analysis, artist ranking, match percentage, rating factor, Haversine distance scoring, and neutral fallback for missing coordinates. Match cards now open the Firebase-backed public artist profile, including stored review summary, styles, services, and portfolio. |
| P3-06 smart booking brief | Integrated; team-flow pending | Generator calculates prices from artist service prices, writes structured `aiBrief`, and is available on `/booking/:id`. Existing booking request UI still needs the team’s final screen integration. |
| P3-07 review summary | Implemented and deployed; live E2E workflow pending | The trusted `onReviewWritten` v2 Function is deployed to `zaffa-2c311` in `us-central1` with `GEMINI_API_KEY` Secret Manager access. It aggregates visible reviews, redacts contact data, calls `gemini-3.5-flash-lite`, and stores both `aiReviewSummary` and legacy `reviewSummary`. Mocked and real Gemini emulator tests passed, including rating/count aggregation, persistence, and regeneration after a new review. Live review submission and artist-profile verification remain pending. |
| P3-08 photo quality | Integrated; Android runtime pending | Offline ML Kit face count runs before AI analysis in portfolio and Look Matcher flows. Device behavior is not verified. |
| P3-09 privacy/prompts | Integrated; wording/team review pending | Notices distinguish transient Look Matcher analysis from retained portfolio uploads. Consent, redaction, centralized versioned prompts, approved tags, schema validation, generic user-facing fallbacks, and Firebase rules are present. App Check, retention, and final wording require team approval. |
| P3-10 bonus | Not evaluated | No accuracy result is claimed. The evaluation requires approximately 20 authorized photos and recorded exact-tag agreement. |

## Validation performed

- Branch and worktree checked before editing.
- Emulator was not launched.
- APK was not built.
- Billing was not enabled.
- Firebase rules were not deployed.
- `onReviewWritten` was deployed to the official `zaffa-2c311` project in
  `us-central1` as a Node.js 22 v2 Function.
- Secret Manager version 1 for `GEMINI_API_KEY` was created and access was
  granted to the deployed Function. No credential value is documented here.
- Container image cleanup was configured to retain images for one day.
- P3-07 mocked Gemini emulator test passed with synthetic artist, completed
  bookings, and reviews.
- P3-07 real Gemini emulator test passed using the local `GEMINI_API_KEY` from
  the free-tier `gahza-ai-test` project. The test verified rating/count
  aggregation, `aiReviewSummary` persistence, and automatic regeneration after
  a second review.
- These results are local-emulator results only; they do not verify production
  Cloud Functions deployment, live Firestore, App Check, Storage, or Android
  ML Kit behavior.

## Current integration notes

- The real `/booking/:id` flow now derives occasion, services, notes, people
  count, reference tags, and artist prices from Firestore instead of using
  sample prices. The `/booking/test` dashboard route intentionally remains a
  standalone sample-data harness.
- No completed review-submission screen exists in this repository. The review
  owner must integrate and test the real review write and successful-review
  callback. The deployed trusted review trigger independently regenerates the
  persisted summary after the review write; the client service only reads the
  protected result.
- Look Matcher distance uses Haversine scoring when existing client and artist
  coordinates are available, and remains neutral otherwise. Match cards now
  open the Firebase-backed artist detail route.
- The review owner must provide the successful-review callback and real
  `artistId`; the booking owner must provide the booking detail/request screen
  hook and final navigation.
