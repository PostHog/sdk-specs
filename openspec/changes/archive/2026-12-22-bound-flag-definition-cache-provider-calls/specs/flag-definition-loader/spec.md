## ADDED Requirements

### Requirement: Flag definition cache provider calls are time-limited and serialized

This refines "External flag definition cache providers", which requires provider waits to be bounded without naming the bound or the rules a bounded call follows.

The SDK SHALL time-limit every call it makes into an external flag definition cache provider — the fetch-decision, read, store, and shutdown operations — whether the provider surface is asynchronous, synchronous, or blocking. A blocking provider method SHALL NOT run on the thread or task the SDK is waiting on, so that the limit applies to it as well. The limit SHALL be 10 seconds per call. It SHALL be an internal constant rather than a public configuration option; an SDK MAY make it injectable for its own tests.

A call that reaches the limit SHALL be treated exactly like a failure of the same operation, so the fallbacks "External flag definition cache providers" already defines apply: a fetch-decision falls back to a direct PostHog fetch when privileged local-evaluation auth is available, a read counts as a cache miss and leaves previously loaded definitions in place, a store leaves the freshly fetched in-memory definitions usable, and a shutdown failure does not stop the rest of SDK shutdown. The SDK SHALL record it as a flag definition cache warning, visible without debug logging.

A result or error the provider produces after the SDK stopped waiting for it SHALL be discarded: it SHALL NOT override the fallback the SDK already took, SHALL NOT be applied to in-memory definitions or written to the shared cache, and SHALL NOT reach application code. The SDK MAY log it.

The SDK SHALL run at most one provider call at a time. While a call the SDK gave up on is still running, a later provider call SHALL fail immediately, with the same fallbacks, rather than running alongside it or waiting a further full limit. A stuck provider therefore cannot pile up threads, tasks, or connections, and an older store cannot land after a newer one. A later call that overlaps a call still inside its limit MAY wait for that call instead of failing.

Once SDK shutdown begins, the SDK SHALL NOT start a new provider call, and a poll or reload already in flight SHALL stop before fetching definitions from PostHog, reading the provider, or storing to it. Shutdown SHALL wait for a running provider call only within that call's own remaining limit. If the call is still running when that wait ends, the provider shutdown operation SHALL be deferred so that it runs once that call returns, SHALL run at most once, and SHALL be the last provider call the SDK makes; if the running call never returns, provider shutdown SHALL NOT run. Neither case SHALL block the rest of SDK shutdown or process exit. The provider shutdown operation SHALL get its own time limit when it runs, and SHALL NOT consume the budget the SDK needs to flush queued events: an SDK whose shutdown takes a caller-supplied timeout SHALL keep the whole shutdown within that timeout.

Every provider failure SHALL be contained at the call boundary, including failures outside the language's ordinary error type — a panic, or an error class such as a placeholder "not implemented" error, an interrupt, or an out-of-memory error. Such a failure SHALL be logged and handled by the same fallbacks as any other provider error, SHALL NOT crash client construction, polling, a reload, or shutdown, and SHALL NOT be raised into another thread. An SDK MAY log a recovered panic or error by type alone so that provider values stay out of the logs.

Why: a shared definition cache is usually a network service, so a provider call can hang as easily as it can fail. Before this, a provider that never returned could stall the definition poller, the first definition load, a flag read waiting on it, and shutdown — and retrying or overlapping calls against an unhealthy backend made that worse. Naming one bound, and the single-call-at-a-time rule that goes with it, keeps provider behavior the same across SDKs that share one cache.

#### Scenario: A hung provider read falls back within the time limit
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the cache provider fetch-decision operation returns false
- **AND** the cache provider read operation never returns
- **WHEN** the flag definition loader refreshes
- **THEN** the refresh should complete within the provider call time limit
- **AND** local feature flag definitions should still include flag "beta-ui"
- **AND** the SDK should record a flag definition cache warning
- **AND** the refresh should not throw

#### Scenario: A result that arrives after the time limit is discarded
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the cache provider fetch-decision operation returns false
- **AND** the cache provider read operation returns cached flag definitions only after the provider call time limit:
  | key      | active | rollout |
  | late-ui  | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** local feature flag definitions should not include flag "late-ui"

#### Scenario: A later call does not overlap a call the SDK gave up on
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation never returns
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes and its first provider call reaches the time limit
- **AND** the flag definition loader refreshes again while that first provider call is still running
- **THEN** the second refresh should not make a provider call
- **AND** the second refresh should complete without waiting for the provider call time limit again
- **AND** a direct flag definition API request should be sent

#### Scenario: A blocking provider surface is bounded like an asynchronous one
- **GIVEN** the SDK exposes a synchronous or blocking convenience provider surface
- **AND** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and a blocking external flag definition cache provider
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the blocking cache provider fetch-decision operation returns false
- **AND** the blocking cache provider read operation blocks and never returns
- **WHEN** the flag definition loader refreshes
- **THEN** the blocking provider method should not run on the thread the SDK waits on
- **AND** the refresh should complete within the provider call time limit
- **AND** local feature flag definitions should still include flag "beta-ui"
- **AND** the SDK should record a flag definition cache warning

#### Scenario: Shutdown defers provider shutdown behind a stuck call and still completes
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** a cache provider read operation is running and has already reached the time limit
- **WHEN** shutdown is called
- **THEN** shutdown should complete without waiting for the running provider call
- **AND** the cache provider shutdown operation should not have been called yet
- **AND** queued events should still be flushed
- **WHEN** the running provider call returns
- **THEN** the cache provider shutdown operation should be called exactly once
- **AND** no further provider call should be made

#### Scenario: A provider failure outside the ordinary error type is contained
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation fails with an error outside the language's ordinary error type
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK is constructed and the flag definition loader refreshes
- **THEN** construction should not throw
- **AND** a direct flag definition API request should be sent
- **AND** local feature flag definitions should include flag "beta-ui"
- **AND** the SDK should record a flag definition cache warning
