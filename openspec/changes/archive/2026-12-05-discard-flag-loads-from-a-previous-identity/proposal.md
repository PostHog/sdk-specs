## Why

`on-feature-flags` says a flag load in flight across `reset()` or `close()` reaches no listener, but
no spec says what happens to the **cache** when such a load completes, and nothing covers an identity
change made by `identify()`.

Reloading on the identity change is not enough on its own. When a `/flags` request for user A is
still in flight, the reload for user B is queued behind it, so A's response arrives first and is
applied: it is persisted under B's distinct id, listeners fire with A's flags, and the SDK marks
flags as loaded. Until B's reload lands, `getFeatureFlag()` returns A's values for B and
`$feature_flag_called` reports them. If B's reload then fails, the failure path keeps the flags
already in the cache, which are A's — persisted across restarts on React Native. On a shared device
that is one user's flags leaking to the next.

## What Changes

- `feature-flag-cache`: a load that was in flight when the identity changed, through `reset()` or an
  `identify()` with a different distinct id, SHALL NOT update the cache, persist, mark flags as
  loaded, or reach listeners, and a stale failure SHALL leave no error state. Project-scoped data in
  the same response (remote config, project session replay settings) MAY still be applied. A caller
  awaiting the stale request gets the new identity's reload result, or the SDK's no-result value.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `feature-flag-cache`: **A flag load from a previous identity does not reach the cache** (added)

## Impact

- Source: posthog-js [#6051](https://github.com/PostHog/posthog-js/pull/6051) (merged 2026-12-04)
  adds an identity epoch to `PostHogCore` and drops a stale `/flags` result on arrival, keeping the
  response's session replay and remote config. It covers posthog-js-lite, posthog-react-native and
  `@posthog/core`, and mirrors what `@posthog/electron` already did. It supersedes
  [#5825](https://github.com/PostHog/posthog-js/pull/5825).
- Other client SDKs are unaudited against this requirement, so no compliance file is re-scored here.
- No existing requirement or scenario changes.
