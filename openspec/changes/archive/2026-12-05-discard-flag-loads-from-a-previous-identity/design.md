## Overview

The contract already covers the listener half of a discarded load, for `reset()` and `close()`, in
`on-feature-flags`. This change puts the cache half next to the cache it governs and extends both to
an identity change made by `identify()`.

## Key Decisions

- The rule lives in `feature-flag-cache`, because the leak is a cache write, not a listener call:
  listeners are one consequence, the persisted flags another. It points back at `on-feature-flags`
  rather than restating that requirement.
- "Identity changed" is `reset()` and an `identify()` whose distinct id differs from the current one.
  An `identify()` with the same distinct id is not an identity change and needs no drop.
- The requirement says explicitly that queuing the reload behind the in-flight request does not
  satisfy it. That is the behavior the SDKs had, and it reads as compliant otherwise.
- The drop mechanism is left open, with an identity generation counter named only as an example. A
  distinct-id comparison is weaker — it misses `identify(a)` → `reset()` → `identify(a)` and
  `reset([anonymousId])` — but the requirement is about the outcome, so it does not mandate one.
- Project-scoped data from a stale response MAY still be applied. Remote config and the project's
  session replay settings do not depend on who the user is, and dropping them would delay replay for
  the rest of the page.
- The awaited-caller rule is stated because dropping the result changes what an in-flight
  `reloadFeatureFlagsAsync()` resolves to; without it an SDK could reasonably resolve with the
  discarded flags.
- Conformance is recorded honestly: posthog-js core and `@posthog/electron` ship it, the other client
  SDKs are unaudited. No compliance file is re-scored on an unaudited behavior.

## Alternatives Considered

- **Extend the `on-feature-flags` requirement instead.** Rejected: it would make a listener
  requirement carry cache and persistence rules, and the scenarios there assert listener calls only.
- **Require a specific mechanism (identity epoch).** Rejected: SDKs without a shared core can satisfy
  the outcome with a per-request identity snapshot or by cancelling the request.
- **Require dropping project-scoped data too.** Rejected: it is not identity-scoped, and posthog-js
  deliberately keeps it.
