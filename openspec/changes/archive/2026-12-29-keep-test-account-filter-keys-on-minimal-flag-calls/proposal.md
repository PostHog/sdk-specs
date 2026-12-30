## Why

PostHog plans to turn on minimal `$feature_flag_called` events by default for new organizations. A minimal event keeps only the allowlist in "Minimal event mode for non-experiment flags", and that breaks test-account filtering for many teams.

A team's test-account filter (`Team.test_account_filters`, edited under "Filter out internal and test users") can hold event-property entries, such as `$host is_not localhost`. Queries with "filter test accounts" on check those entries on each event row, and a missing property passes an `is_not`, `not_icontains` or `not_regex` check. A minimal event from localhost, staging, or internal traffic that drops the filtered property therefore counts as real traffic.

Measured on 2026-12-04 against the allowlists SDKs ship today, 40% (US) and 36% (EU) of active projects filter on `$host` as their only dropped key, and 2.8% (US) and 3.7% (EU) filter on other dropped keys. Those are mostly customer super properties such as `environment`, `is_internal`, `env`, `app_env` and `is_test`. No fixed allowlist can name customer keys, and an admin can add an entry after minimal events are on, so the server computes a keep list per team and sends it with the flags payloads.

## What Changes

- **Added requirement** `Per-team keep list for minimal flag-called events` in `feature-flag-called-tracker`:
  - New fields: `minimalFlagCalledEventsKeep` (array of strings) on the `/flags` response, and `minimal_flag_called_events_keep` on the legacy and version 2 local-evaluation definitions feeds.
  - A team with a non-empty list gets the list instead of the `true` boolean, so SDKs that predate the list send full events.
  - The gate is on when the boolean is exactly `true` or the list is a non-empty array of strings. An empty array or a value that is not an array of strings does not turn it on, and does not make the SDK reject the rest of the payload.
  - A minimized event keeps the SDK's allowlist plus every listed key the full event carries, with the full event's value. The SDK never adds a property. A listed key wins over the other strip rules, including rules for minimized events in other specs.
  - An experiment-linked flag still sends the full event.
  - The gate and the list come from the same response or definitions snapshot. Clients store the list with the gate, replace it on each stored response, and clear it when a response lacks it or the gate is cleared. A client that shares storage with an earlier SDK version should tie the list to the flags it came with. Server SDKs take it from each definitions payload and keep it through a `304`.
  - A non-normative note records how the server builds the list (event-type test-account filter keys, leave-outs, virtual property expansion, key names only, failing closed), so SDKs do not depend on it.
  - Nineteen scenarios cover the gate combinations, malformed lists, missing and case-mismatched keys, an experiment-linked flag, the strip-rule overrides, client replace, failure and restart, and local evaluation with a `200` or a `304`.
- **Modified requirement** `Minimal event mode for non-experiment flags` in `feature-flag-called-tracker`: the gate bullet names the list fields, the strip rules (everything else, server `$current_url` and device properties, config version 1 attribution names) except listed keys, the persistence paragraph covers the list, and a note defines the scenario steps that set the gate. Its categories and scenarios are otherwise unchanged.
- **Modified requirement** `External flag definition cache providers` in `flag-definition-loader`: `minimal_flag_called_events_keep` joins the canonical shared-cache field names, and cached data carries a valid list unchanged. Cached definitions whose gate or list differs from what the stored ETag validates drop that ETag, so a `304` cannot keep a stale list. The cached boolean is never `true` because of the list, so an older SDK that shares the cache does not minimize without it. Scenarios load cached data with and without the list, store it, leave an invalid list out, and drop the ETag.
- **Modified requirement** ``Shared definition caches keep config version 1 entries in `flags` `` in `flag-definition-loader`: a scenario names the keep list among the cached fields.
- **Modified requirements** in `session-replay-debug-properties` (the required keys, the queue-depth key, `$recording_status`, and the disabled shape) and `capture` (`Events omit the properties PostHog does not store`): their rules for a minimized event except a key that the keep list names.
- **Modified requirement** `Loading the version 2 feed` in `flag-rules-v2-local-evaluation`: the SDK reads `minimal_flag_called_events_keep` from the version 2 feed.
- **Modified requirement** `Exposure capture is built in one best-effort step` in `experiment-exposure`: the keep list is an input of the shared event-build step, next to the gate.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `feature-flag-called-tracker`: adds the keep-list requirement and points the minimal-event requirement at it.
- `flag-definition-loader`: the shared cache carries `minimal_flag_called_events_keep`.
- `flag-rules-v2-local-evaluation`: the version 2 feed carries `minimal_flag_called_events_keep`.
- `experiment-exposure`: the event-build step takes the keep list.
- `session-replay-debug-properties`: a listed replay debug key survives minimization.
- `capture`: a listed property that the caller supplies survives minimization.

## Impact

- The six specs above are updated through this change's deltas.
- posthog/posthog computes the list from `test_account_filters`, stores it in the team metadata cache, and sends it on `/flags` v2 and v4 and on both definitions feeds.
- Every SDK that implements minimal events needs to read the list, add it to its allowlist, and store it with the gate: posthog-js (browser, Node and React Native through the shared core), posthog-ios, posthog-android, posthog-flutter on desktop, posthog-python, posthog-go, posthog-ruby, posthog-php, posthog-dotnet, posthog-rs and posthog-java. Until an SDK does, a team with a list gets full events from it, which is the behavior for teams with minimal events off.
- SDKs that persist local-evaluation definitions through an external cache provider need to round-trip `minimal_flag_called_events_keep`.
- No acceptance-harness changes. The new scenarios use steps that set the list fields, which no harness binds yet, so they stay in this spec until one does.
