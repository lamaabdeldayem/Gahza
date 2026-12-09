# Part 3 approved style taxonomy

The source of truth is `StyleTags` in `lib/core/constants.dart`. AI responses
are filtered through `StyleTags.validateTags`; values outside the list are not
stored or used for ranking. The taxonomy covers makeup, skin finish, eyes,
lips, hair, and hijab-friendly styling.

Canonical Firestore values use spaces, for example `soft glam` and `full glam`.
The validator accepts the legacy underscore spelling from the independent Part 3
prototype (for example `soft_glam`) and converts it to the canonical value
before storage or ranking.

The team should review and approve any vocabulary change before collecting P3-10
evaluation results.
