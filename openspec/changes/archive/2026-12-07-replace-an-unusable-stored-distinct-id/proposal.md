## Why

`setup` says only that it "restores persisted local state", and `get-distinct-id` says a missing
stored identity falls back to an anonymous id. Neither says what a client SDK does with a stored
`distinct_id` that is present but cannot be used as an identifier — a JSON `null`, `false`, an
object, or a placeholder string. A browser that has one in its `ph_<token>_posthog` entry restores
it on every page load and sends it on every event, and ingestion discards those events with
"Discarded event with no distinct ID" until the storage is cleared. App code calling
`register({ distinct_id: null })`, or an older SDK version, can put one there.

posthog-js now repairs this at init, and the fix notes it goes beyond what the specs say.

Source:

- posthog-js [#6046](https://github.com/PostHog/posthog-js/pull/6046) `fix(browser): replace
  invalid persisted distinct IDs on init`: `_hasValidDistinctId()` and the repair in `_init`
  (`packages/browser/src/posthog-core.ts`), `INVALID_DISTINCT_ID_IDENTITY_BOUND_PROPERTIES` in the
  same file and `COOKIE_IDENTITY_BOUND_LOCAL_PROPERTIES` in `packages/browser/src/storage.ts` for
  the state the repair drops.

## What Changes

- `setup`: add a requirement that a stored distinct id which is not usable as an identifier is
  treated as missing, replaced with a newly generated anonymous id, and that the state bound to the
  previous owner is dropped before feature flags load, while the device id, consent, session and
  app-registered super properties are kept.
- `setup`: record the repair in **Behavior** item 5 and in **State written**.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `setup`: one added requirement, plus narrative in **Behavior** and **State & lifecycle**.

## Impact

Not a breaking change for an SDK that already stores a usable id: the repair only runs when the
stored value is unusable, which no SDK writes on purpose.

- **posthog-js (browser)** implements the requirement today, including the placeholder strings and
  the cookieless sentinel that its `identify` refuses.
- **Other client SDKs** (iOS, Android, Flutter, React Native, Unity, KMP) have not been audited for
  this. Their typed storage makes a `null` or boolean id less reachable than in the browser, but an
  empty string and a placeholder string are not. They adopt the requirement when they are audited.
- **Server SDKs**: out of scope, they hold no ambient identity.
