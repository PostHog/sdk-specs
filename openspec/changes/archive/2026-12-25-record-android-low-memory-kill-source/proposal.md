## Why

`posthog-android` now reports low memory kills (the OS killing a process under device memory
pressure) as exception events, read from `ApplicationExitInfo` records on a later launch. That
capture boundary emits a new first-party `$exception_source` value, `android.low_memory_kill`,
which the canonical source table in `exception-event-metadata` does not list. The SDK PR itself
records the gap: "The new `$exception_source` value `android.low_memory_kill` needs adding to the
source table in the `exception-event-metadata` spec."

Source:

- SDK PR: [posthog-android#1093](https://github.com/PostHog/posthog-android/pull/1093)
  (merged 2026-12-23).
- Shipped values on `posthog-android` `main`,
  `posthog-android/src/main/java/com/posthog/android/errortracking/PostHogNativeCrashIntegration.kt:197,926-941`:
  `$exception_source` is `android.low_memory_kill`, `$exception_level` is `fatal`, and the single
  exception entry carries `mechanism.handled` `false` and `mechanism.synthetic` `true`.

## What Changes

- `exception-event-metadata` ("Capture category and concrete capture source"):
  - Add `Android low memory kill exit record` → `android.low_memory_kill` to the canonical
    first-party source table.
  - Add a scenario pinning the source, `mechanism.handled` `false`, and `$exception_level`
    `fatal` for a kill reported from an operating-system exit record.

No other requirement changes. `mechanism.synthetic` `true` for this event already follows the
existing "Explicit synthetic state" rule for a non-exception input converted into an exception
representation, and `fatal` / `handled: false` already follow the existing capture-boundary
defaults for a terminating boundary.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `exception-event-metadata`: canonical `$exception_source` table and one added scenario inside
  "Capture category and concrete capture source".

## Impact

- Documentation-level only: it records a value an SDK already emits. No public API or wire-format
  change, and no behavior change for SDKs that do not report out-of-memory kills.
- Deliberately out of scope, pending more than one shipped implementation: the `memory_exception`
  `mechanism.type` category, the `OutOfMemory` exception type and message, and the
  `$memory_*` / `$app_exit_*` / `$heap_*` property families that `posthog-android#1093` introduced.
  The matching iOS work ([posthog-ios#1225](https://github.com/PostHog/posthog-ios/pull/1225)) is
  still open, so the cross-SDK shape of those is not settled yet.
