# Flag Definition Loader Specification

## Purpose

`flag-definition-loader` is the internal component that fetches, caches, and refreshes **feature flag definitions for local evaluation**.

It is distinct from the client-side feature-flag value cache:

- **feature-flag-cache** stores evaluated/current flag values and payloads for an identity
- **flag-definition-loader** stores the rule definitions needed to compute flag values locally

This component typically manages:

- polling for local-evaluation definitions
- ETag-based conditional fetches
- in-memory definition state
- optional shared/external definition caches across workers
- startup/shutdown of the polling lifecycle

## Applicability

`both` — audited implementations are especially important for server-side SDKs that support local evaluation, but the abstraction is broadly applicable to any SDK that periodically downloads flag definitions and evaluates locally. Some client wrappers, such as Flutter, expose ordinary feature-flag preload settings without owning a separate local-evaluation definition loader.

## Public signature(s)

No single public API.

Canonical internal operations look like:

```ts
loadDefinitions(force?: boolean): Promise<void>
getDefinitions(): Definitions | undefined
startPolling(): void
stopPolling(): Promise<void> | void
clear(): void
```

## Behavior

1. **Require privileged configuration when necessary.** Local-evaluation definition loading usually requires a personal/admin API key or equivalent privileged auth. Server SDKs may instead use workload identity, a short-lived token exchanged from the platform's OIDC token (see `workload-identity`), or read definitions from an external cache provider; see the local-evaluation auth options requirement below.
2. **Fetch flag definitions from a dedicated local-evaluation endpoint.** This is separate from per-user `/flags` / `/decide` evaluation requests.
3. **Use conditional requests where supported.** ETags (or equivalent validators) are stored and sent back on subsequent requests so unchanged definitions can return `304 Not Modified`.
4. **Update in-memory definition state on success.** Successful fetches replace the currently loaded definitions and derived indexes/maps.
5. **Preserve prior definitions on non-modified responses.** A `304` keeps current definitions but may still update the stored ETag.
6. **Optionally integrate with shared/external caches.** Some SDKs let only one worker fetch definitions while others read the latest definitions from a distributed cache provider.
7. **Start and maintain a poll loop.** Once enabled, the loader periodically refreshes definitions in the background. The caller can disable the recurring refresh and drive it manually instead; see "Automatic definition polling can be disabled".
8. **Handle quota or auth errors specially.** Some implementations clear definitions or back off polling when the API key is invalid, quota limited, or not authorized.
9. **Expose readiness to higher layers.** Callers can ask whether local evaluation is ready and then use the loaded definitions in the evaluator.
10. **Clear definitions on explicit reset/clear.** When local evaluation is disabled, quota limited, or reset, the loader drops the in-memory definitions and associated ETag state.
11. **Distinguish local-evaluation definition loading from ordinary feature-flag preloading.** Some wrappers expose only end-user flag preload/config knobs, not the privileged definition-loader itself. Flutter's Dart config includes the `projectToken` and a `preloadFeatureFlags` toggle, and its setup path forwards those into the platform SDKs or hooks into an existing browser SDK, but it exposes no Dart-side personal/admin API key, ETag state, or definition-polling API for local-evaluation rule documents.

## State & lifecycle

### State read

- personal/admin API key, workload identity token, or other local-evaluation auth
- poll interval configuration
- prior ETag / cache validator
- optionally external shared cache contents and cache-provider coordination state

### State written

- loaded flag definitions
- derived lookup maps (flags-by-key, group-type mappings, cohort definitions)
- ETag / cache validator
- polling lifecycle state (`started`, next interval / backoff, timers)
- optional shared cache contents via cache-provider callbacks

### Lifecycle behavior

- Loader is usually initialized with the SDK but may stay inactive until local evaluation is requested.
- First load often kicks off background polling, unless the caller has disabled automatic polling.
- Poll loops run until shutdown/disposal.
- Shutdown clears timers/tasks and may release distributed-cache coordination resources.
- Wrapper SDKs may have no definition-loader lifecycle of their own. Flutter forwards setup config to native SDKs over the method channel, and Flutter Web attaches to an already-initialized `posthog-js` instance plus `onFeatureFlags` callback wiring rather than starting a Dart-owned definition poller.

## Error handling

- Definition-load failures should not crash caller code.
- Transient failures keep the last known good definitions when available.
- Unauthorized / invalid-key / quota-limited conditions may clear local definitions and stop or back off polling. With workload identity, a failed token exchange or a `401` on a definitions request sent with a workload token does neither (see `workload-identity`).
- Shared cache provider failures are logged and generally fall back to direct API fetches.

## Concurrency & ordering guarantees

- Only one definition load should be active per loader instance at a time.
- Concurrent callers should observe either the previous definition set or the newly-loaded set, not a partial update.
- Poll loops and manual refreshes should coordinate through shared state (`loadingPromise`, started flags, atomic references, etc.).

## Interactions

- **local-feature-flag-evaluator** consumes the loaded definitions to compute flags locally.
- **http-client** performs the actual authenticated request to fetch the definitions.
- **feature-flag-cache** is separate: it stores evaluated values, not the definition documents themselves.
- **remote-config** may influence whether local evaluation is enabled, but definition loading is a separate flow.
- **wrapper setup / preload surfaces** can look similar while being semantically different. Flutter's `preloadFeatureFlags` and `onFeatureFlags` settings relate to ordinary feature-flag value loading/callbacks, not to a Dart-owned privileged definition-loader for local evaluation.
- **workload-identity** supplies a short-lived workload token for definitions requests in place of a stored key, and decides when to refresh it.
## Requirements
### Requirement: Canonical flag-definition-loader behavior

The SDK SHALL implement the canonical `flag-definition-loader` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Loader fetches and caches local evaluation definitions
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the definition cache should be marked fresh

#### Scenario: Loader keeps stale definitions when refresh fails
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock server will fail the next flag definition request with status 503
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** the SDK should record a flag definition refresh warning

#### Scenario: Loader refreshes after polling interval
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "30 seconds"
- **WHEN** the SDK clock advances by "30 seconds"
- **THEN** the flag definition loader should request fresh definitions

### Requirement: External flag definition cache providers

The SDK SHALL treat an external flag definition cache provider as the canonical extension point for sharing local-evaluation flag definitions across distributed or stateless SDK instances. Implementations MAY adapt provider type names, method names, and return types to platform idioms, but the provider contract SHALL preserve these operations and outcomes:

- retrieve cached flag definition data, returning data or an absent value when the shared cache is empty
- decide whether the current SDK instance should fetch fresh definitions from PostHog
- receive freshly fetched definitions after a successful PostHog API load so they can be stored in the shared cache
- clean up provider resources during SDK shutdown

The cached data SHALL contain the complete local-evaluation definition set: feature flag definitions, group type mapping, cohort definitions, and the top-level `property_matching_version` associated with that snapshot. Older cached data omitting the version SHALL load as legacy; freshly hydrated data omitting it SHALL NOT inherit a previous v2 selector. Every supported provider representation, API projection, on-disk cache, or database-backed definition store SHALL retain the version together with the rules on serialization and hydration. This requirement does not require adding a new cache backend. SDKs MAY expose this as typed data, JSON-compatible maps, or equivalent structures. Shared cache payload field names SHALL use snake_case, matching the flag-definitions endpoint, including `flags`, `group_type_mapping`, `cohorts`, `minimal_flag_called_events`, and `property_matching_version`. SDKs SHALL write and read these canonical field names so that definitions can be shared across SDKs without renaming payload fields.

A configured provider is an alternative source of local-evaluation definitions to privileged local-evaluation auth, which "Local-evaluation auth options" defines. The SDK SHALL NOT refuse to load definitions, clear loaded definitions, or fall back to remote per-user evaluation solely because no privileged local-evaluation auth is configured, when a provider is configured. A provider SHALL NOT by itself enable local evaluation: an explicit local-evaluation opt-out, or a disabled client, remains effective.

On each loader refresh with a provider and privileged local-evaluation auth configured, the SDK SHALL call the provider's fetch-decision operation before making a direct flag-definition API request. With workload identity, the SDK SHALL exchange for a workload token only when it is about to make that direct request, so an instance that reads definitions from the provider cache makes no exchange. If the provider says this instance should fetch, the SDK SHALL fetch from PostHog, update in-memory definitions, and then call the provider's store operation with the fetched data. If the provider says this instance should not fetch, the SDK SHALL try to load definitions from the provider cache and update in-memory definitions from that data without making a direct API request. If the provider cache is empty or unavailable while previous definitions are loaded, the SDK SHALL keep using the previous in-memory definitions rather than clearing local evaluation. If no definitions are loaded and privileged local-evaluation auth is configured, the SDK MAY bypass the negative fetch decision and fetch directly so local evaluation can recover from an empty shared cache.

On each loader refresh with a provider configured and no privileged local-evaluation auth, the SDK SHALL read definitions directly from the provider cache. Such a keyless consumer cannot act on a positive fetch decision, so the SDK SHALL NOT call the fetch-decision operation, SHALL NOT call the store operation, and SHALL NOT send a direct flag-definition API request. A keyless cache miss or provider read failure SHALL leave any previously loaded definitions in place and SHALL NOT be reported as an authentication, authorization, or HTTP failure; a genuine provider error is still recorded as a cache warning.

Provider methods MAY be synchronous or asynchronous where appropriate for the language/runtime. SDKs that expose or accept asynchronous provider methods SHALL wait for provider results before deciding the refresh, store, or shutdown outcome, and SHALL bound or otherwise contain asynchronous waits so a misbehaving provider cannot hang the SDK indefinitely. SDKs MAY expose a synchronous/blocking convenience provider surface in runtimes where that is idiomatic, including by adapting blocking methods into the asynchronous provider contract.

Provider errors, rejected asynchronous results, malformed cache data, and provider timeouts SHALL be handled defensively: they SHALL be logged or reported as SDK warnings, SHALL NOT crash application code, and SHALL NOT erase previously loaded valid definitions. A fetch-decision failure SHALL default to a direct PostHog fetch when privileged local-evaluation auth is available. A store failure SHALL leave freshly fetched in-memory definitions usable. A shutdown failure SHALL NOT prevent the rest of SDK shutdown from proceeding.

#### Scenario: Sync provider results are used where supported
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and a synchronous external flag definition cache provider
- **AND** the synchronous cache provider fetch-decision operation returns false
- **AND** the synchronous cache provider returns cached flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** no direct flag definition API request should be sent

#### Scenario: Loader stores definitions after this instance fetches
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation returns true
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the cache provider should receive flag definition cache data containing flags, group type mapping, cohorts, and the snapshot matching version (legacy when omitted)

#### Scenario: Async provider results are awaited where supported
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an async external flag definition cache provider
- **AND** the async cache provider fetch-decision operation resolves false
- **AND** the async cache provider resolves cached flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** the loader should wait for the async provider results before completing the refresh
- **AND** local feature flag definitions should include flag "beta-ui"
- **AND** no direct flag definition API request should be sent

#### Scenario: Provider read failures preserve previously loaded definitions
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the cache provider fetch-decision operation returns false
- **AND** the cache provider read operation fails
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** the SDK should record a flag definition cache warning
- **AND** the refresh should not throw

#### Scenario: Provider fetch-decision failures fail safe to direct fetch
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation fails
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** a direct flag definition API request should be sent
- **AND** local feature flag definitions should include flag "beta-ui"
- **AND** the SDK should record a flag definition cache warning

#### Scenario: Provider shutdown is invoked and isolated from SDK shutdown
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider shutdown operation fails
- **WHEN** shutdown is called
- **THEN** the cache provider shutdown operation should have been called
- **AND** shutdown should not throw because of the cache provider failure
- **AND** the SDK should record a flag definition cache warning

#### Scenario: Shared payloads are readable across SDKs
- **GIVEN** one SDK has fetched definitions containing `flags`, `group_type_mapping`, `cohorts`, `minimal_flag_called_events`, and `property_matching_version`
- **WHEN** that SDK publishes the definitions through its external cache provider
- **THEN** the shared payload should retain those field names and values
- **WHEN** another SDK with local evaluation enabled reads that payload through its external cache provider with the fetch-decision operation returning false
- **THEN** it should load the definitions and metadata without renaming payload fields
- **AND** no direct flag definition API request should be sent

#### Scenario: Keyless consumer reads the shared cache without a decision or a fetch
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and no privileged local evaluation auth
- **AND** the cache provider returns cached flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the cache provider fetch-decision operation should not have been called
- **AND** the cache provider should not receive flag definition cache data
- **AND** no direct flag definition API request should be sent

#### Scenario: Keyless cache miss is not reported as an auth failure
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and no privileged local evaluation auth
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the cache provider read operation returns no cached data
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** no direct flag definition API request should be sent
- **AND** the SDK should not record a flag definition authorization error
- **AND** the refresh should not throw

#### Scenario: Workload identity fetches and stores only when this instance fetches, where supported
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and workload identity for project "12345" with a file token source
- **AND** the cache provider fetch-decision operation returns true
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** the flag definitions request header "Authorization" should equal "Bearer workload-token-1"
- **AND** local feature flag definitions should include flag "beta-ui"
- **AND** the cache provider should receive flag definition cache data containing flags, group type mapping, cohorts, and the snapshot matching version (legacy when omitted)

#### Scenario: Workload identity reading the shared cache makes no exchange, where supported
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, an external flag definition cache provider, and workload identity for project "12345" with a file token source
- **AND** the cache provider fetch-decision operation returns false
- **AND** the cache provider returns cached flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** no direct flag definition API request should be sent
- **AND** the mock server should receive no token exchange requests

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

### Requirement: Definition snapshots retain the property matching version

The loader SHALL deserialize the definitions response's top-level `property_matching_version` and retain it with the complete definition snapshot, including flags, group type mapping, cohorts, and derived indexes. Exactly numeric `2` SHALL select explicit property matching. Missing or `1` SHALL select released service legacy semantics. Other versions SHALL NOT enable v2; the evaluator SHALL use legacy fallback unless it has an existing safe-inconclusive policy for unsupported versions. Ordinary older responses and cached snapshots SHALL load without throwing. This selector SHALL NOT be inferred from individual flag `version` or the `/flags?v=2` evaluated-response format.

A successful fresh response SHALL atomically replace definitions and matching version. A fresh response or cache hydration omitting the field SHALL reset matching to legacy even after v2. A transient API failure, `304 Not Modified`, or empty/unavailable/failed provider read that preserves existing definitions SHALL preserve their matching version as well. A `304` MAY update the ETag without replacing the snapshot. If existing loader policy explicitly clears definitions (for example reset, unauthorized, or quota handling), it SHALL clear the associated version state too; the next older snapshot SHALL default to legacy.

A change of matching version alone SHALL count as a definition-state change even if all flag definitions and individual flag versions are identical. Any locally cached evaluation results SHALL be invalidated or isolated by the new snapshot/version before subsequent evaluations. In-flight evaluations SHALL retain their captured snapshot. The rule applies to direct API fetches and every supported provider/cache hydration path, including synchronous and asynchronous paths.

#### Scenario: Initial definitions select missing 1 and 2 semantics

- **WHEN** initial definitions contain a flag comparing `false` to present property `"banana"`
- **THEN** an omitted version or `1` should evaluate to true locally
- **AND** version `2` should evaluate to false locally
- **AND** individual flag version `2` alone should not select explicit matching

#### Scenario: Version-only refreshes invalidate evaluated results

- **GIVEN** a version-1 snapshot has cached a true result for `exact false` against `"banana"`
- **WHEN** otherwise identical definitions are refreshed with version `2`
- **THEN** the next local result should be false
- **WHEN** otherwise identical definitions are refreshed with version `1`
- **THEN** the next local result should be true
- **AND** no remote evaluation should be needed to obtain any of these results

#### Scenario: Fresh omission resets a previous explicit snapshot

- **GIVEN** version-2 definitions are loaded
- **WHEN** a successful API response or cache hydration supplies a new snapshot without `property_matching_version`
- **THEN** the newly loaded snapshot should use legacy semantics rather than retaining version 2

#### Scenario: Failed or non-modified refresh preserves snapshot and version

- **GIVEN** version-2 definitions with ETag `current` are loaded
- **WHEN** the next refresh fails with `503`, returns `304`, or reads an empty or failed provider cache
- **THEN** the previous definitions and version 2 should remain paired and usable
- **AND** `exact false` against `"banana"` should still return false locally

#### Scenario: Cached definitions round trip the matching selector

- **GIVEN** the loader successfully fetched definitions with version `2`, a company group mapping, and a recursive dynamic cohort
- **WHEN** the snapshot is stored and hydrated by another instance through a supported definition cache
- **THEN** flags, group mapping, cohorts, and version 2 should survive together
- **AND** the second instance should use explicit property matching without a direct definition API request
- **WHEN** an older cache entry omitting the version is hydrated
- **THEN** it should load without throwing and use legacy matching, even if the instance previously held v2

#### Scenario: Clearing definitions clears matching state

- **GIVEN** version-2 definitions are loaded
- **WHEN** the loader explicitly clears definitions and later loads an older snapshot without a version
- **THEN** that snapshot should use legacy matching and no v2 evaluation cache should be reused

### Requirement: Holdout metadata survives definition loading and caching

The definition loader SHALL preserve `filters.holdout.id` and `filters.holdout.exclusion_percentage` when hydrating local evaluator definitions. Typed models, API projections, and supported definition-cache serialization and deserialization SHALL retain these fields without truncating fractional percentages. Refreshes SHALL replace holdout configuration with the new definition snapshot, including removing a previous holdout when the refreshed definition omits it. This does not require a new cache backend.

#### Scenario: Shared cache retains holdout membership (@server)
- **GIVEN** the definition API returns an active flag with holdout id 727 and exclusion percentage 12.5
- **WHEN** one SDK instance stores those definitions in a configured shared cache and another instance loads them
- **THEN** the loaded flag should retain holdout id 727 and exclusion percentage 12.5
- **AND** both instances should calculate identical holdout membership for the same bucketing identity

#### Scenario: Refresh removes an old holdout (@server)
- **GIVEN** cached definitions contain an active flag with a 100 percent holdout
- **WHEN** a replacement definition snapshot omits that flag's holdout configuration
- **THEN** subsequent local evaluations should use ordinary release conditions rather than the previous holdout

### Requirement: Automatic definition polling can be disabled

A server SDK that polls for local-evaluation flag definitions SHALL let the caller turn the recurring refresh off while keeping local evaluation. The SDK SHALL express it as an explicit disabled setting on the polling-interval configuration option, distinct from omitting the option: the value `0` disables polling, and where the option is nullable an explicit `null`, `nil` or `None` also disables it. Where the language cannot tell a zero value from an omitted option and the SDK already treats zero as "use the default" (for example a Go `time.Duration` field), the SDK SHALL keep zero as the default and SHALL instead offer a separate boolean option that disables polling. A negative value SHALL NOT be the disabled setting, except where the platform already has a standard negative "infinite" duration that the option accepted before as "never refresh", such as .NET's `Timeout.InfiniteTimeSpan`. That value SHALL keep disabling polling. Omitting the option SHALL keep the default interval, and an explicit positive interval SHALL follow "Definition polling interval default and minimum".

When polling is disabled, the loader SHALL still perform its initial definition load, SHALL still evaluate flags locally from the loaded definitions, and SHALL NOT schedule a recurring refresh timer or task. Disabling polling SHALL NOT disable local evaluation, clear loaded definitions, or force remote evaluation for flags the definitions can resolve.

The loaded definitions SHALL remain unchanged until the caller refreshes them through the SDK's manual refresh surface (for example `reloadFeatureFlags()`), which SHALL fetch fresh definitions as it does when polling is enabled. Keeping the definitions current is the caller's responsibility while polling is disabled. Once definitions have loaded, the SDK SHALL NOT compensate by refreshing on evaluation. The only refresh a flag read may start is the retry of a failed initial load described below.

When polling is disabled, the SDK SHALL log one line when the setting is applied, at a level that is visible without debug logging, saying that automatic polling is off and that definitions refresh only through the manual refresh surface. Definitions that never refresh are easy to miss otherwise, for example when an unset environment variable turns into the disabled value.

If no definitions have loaded successfully yet while polling is disabled, because the initial load failed, a flag read that needs local definitions SHALL retry the load, with a backoff. The SDK SHALL NOT start a retry while another load is in flight, or sooner than the backoff after the previous failed attempt. The backoff SHALL start at 5 seconds after the first failed attempt, double after each further failed attempt, and stop growing at 60 seconds. A read during the backoff SHALL NOT start a request and SHALL behave as it does when definitions are not loaded. The read that starts a retry MAY wait for it and evaluate with the definitions it loads, or MAY start it in the background and behave as it does when definitions are not loaded. An SDK that keeps definitions fetches off the flag read path, so a read never waits on a definitions request, SHOULD start retries in the background. Reads after a successful retry SHALL use its definitions. Once a load succeeds, flag reads SHALL NOT trigger loads again. A manual refresh is not limited by this backoff, and its success also ends the retries. Every failed attempt counts toward the backoff, including unauthorized, forbidden and quota-limited responses: the SDK SHALL keep retrying on reads at most once per backoff period rather than stop, so local evaluation recovers once the key or quota is fixed. This is still less traffic than an SDK with polling enabled, which keeps polling at its interval after those responses.

Why: the SDKs differed after a failed first load with polling off. Waiting gives the triggering read a local answer as soon as PostHog recovers, but blocks reads for up to the request timeout while it is down. Retrying in the background keeps reads fast during an outage, at the cost of one read that is not answered locally during recovery. Some retried on every flag read, which sent one blocking, billed definitions request per read during an outage. Others never retried until a manual refresh, which could leave local evaluation empty until a restart.

A failed refresh SHALL preserve the loader's existing failure behavior without scheduling a recurring timer that the disabled setting suppressed. Existing rules for preserving prior definitions on failure, conditional requests, quota or auth errors, and backoff apply unchanged to the refresh paths where the SDK already applies them. An explicit manual refresh surface that force-reloads definitions MAY bypass existing backoff.

This setting SHALL affect only definition polling. Other SDK timers, such as event-flush and request-timeout timers, SHALL be unaffected.

#### Scenario: Zero disables polling, where zero is the disabled setting
- **GIVEN** the SDK uses `0` as its disabled setting
- **AND** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "0 seconds"
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "30 minutes"
- **THEN** the flag definition loader should not request fresh definitions
- **AND** no flag definition refresh timer should be pending

#### Scenario: Disabled polling logs that definitions refresh only manually
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **THEN** the SDK should log that automatic flag definition polling is disabled

#### Scenario: A failed initial load is retried on reads with a backoff while polling is disabled
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the mock server fails every flag definition request with status 503
- **AND** the initial flag definition load has failed
- **WHEN** a flag is read 20 times within "1 second"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "5 seconds" and a flag is read
- **THEN** the flag definition loader should request fresh definitions once
- **WHEN** the SDK clock advances by "5 seconds" and a flag is read
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "5 seconds" and a flag is read
- **THEN** the flag definition loader should request fresh definitions once

#### Scenario: A successful retry stops read-triggered loads
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the initial flag definition load has failed
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK clock advances by "5 seconds" and flag "beta-ui" is read
- **THEN** the flag definition loader should request fresh definitions once
- **WHEN** the retry has finished and flag "beta-ui" is read
- **THEN** the flag "beta-ui" should evaluate locally
- **WHEN** the SDK clock advances by "30 minutes" and flag "beta-ui" is read
- **THEN** the flag definition loader should not request fresh definitions

#### Scenario: Disabled polling still loads definitions once
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the SDK finishes its initial flag definition load
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the flag "beta-ui" should evaluate locally without a remote feature flag evaluation request

#### Scenario: Disabled polling schedules no recurring refresh
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "30 minutes"
- **THEN** the flag definition loader should not request fresh definitions
- **AND** no flag definition refresh timer should be pending

#### Scenario: Manual refresh updates definitions while polling is disabled
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock server will return flag definitions:
  | key      | active | rollout |
  | beta-ui  | true   | 100     |
  | new-flag | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "new-flag"

#### Scenario: A failed manual refresh preserves definitions without starting a timer
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** flag definition polling is explicitly disabled
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock server will fail the next flag definition request with status 503
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** no flag definition refresh timer should be pending

### Requirement: Awaiting a manual definition refresh

A server SDK MAY expose a manual local-evaluation definition refresh whose completion the caller can observe: an awaited call, a returned promise or future, or a returned error. An SDK that exposes one SHALL complete it only once the refresh has finished and the definitions local evaluation reads are the ones that refresh produced. Scheduling the fetch and returning SHALL NOT count as completion. An SDK MAY keep a separate schedule-and-return refresh surface alongside it, provided the two are distinct named surfaces.

A refresh surface that can report an outcome SHALL report the failure that kept the fetched definitions from being published (an unsuccessful status, a quota-limited definitions response, or a body the SDK cannot decode), and SHALL NOT report success for it. With workload identity, the refresh SHALL report its outcome as "A failed exchange never stops flag evaluation" in `workload-identity` requires. A failed refresh SHALL preserve the loaded definitions, except where this capability's existing quota or auth policy clears them. Reporting a failure SHALL NOT by itself stop the background poll loop or change its schedule.

A refresh that accepts a caller deadline or cancellation SHALL return control when that deadline ends or the caller cancels, and SHALL report that outcome rather than success.

Whether a refresh refuses, reports an error, or is a logged no-op when local evaluation is not configured (no privileged local-evaluation auth, or local evaluation disabled) is SDK-specific.

Known gap: posthog-node's `reloadFeatureFlags()` returns a promise that resolves after a failed refresh as well as a successful one. An unauthorized, forbidden or rate-limited response, or an undecodable body, is passed only to the `onError` callback; a quota-limited or server-error response is not reported at all. A follow-up should reject the promise on those failures.

#### Scenario: An awaited refresh completes with the fetched definitions in use
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the SDK exposes a manual definition refresh with an observable completion
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock server will return flag definitions:
  | key      | active | rollout |
  | beta-ui  | true   | 100     |
  | new-flag | true   | 100     |
- **WHEN** the manual definition refresh completes
- **THEN** local feature flag definitions should include flag "new-flag"
- **AND** the refresh should not report a failure

#### Scenario: A failed refresh reports the failure and keeps the definitions
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the SDK exposes a manual definition refresh with an observable completion
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock server will fail the next flag definition request with status 500
- **WHEN** the manual definition refresh completes
- **THEN** the refresh should report a failure
- **AND** local feature flag definitions should still include flag "beta-ui"

#### Scenario: A quota-limited refresh reports a failure
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the SDK exposes a manual definition refresh with an observable completion
- **AND** the mock server will answer the next flag definition request as quota limited
- **WHEN** the manual definition refresh completes
- **THEN** the refresh should report a failure

### Requirement: Shared definition caches keep config version 1 entries in `flags`

An SDK that requests the version 2 definitions feed (`flag-rules-v2-local-evaluation`) SHALL write only config version 1 entries, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines them, to the `flags` field of the data it hands to an external flag definition cache provider or another supported definition store. It SHALL write every other entry of the feed, in feed order, to a separate field named `flags_v2`, and SHALL omit `flags_v2` when there is no such entry. An entry whose `filters.version` is a boolean, a string or `null` therefore goes to `flags_v2`, and `true` is not `1`. The other fields of the cached data do not change. The SDK ignores the feed field `null_counts_as_not_set` for now, as "Loading the version 2 feed" in `flag-rules-v2-local-evaluation` says, so the cached data need not carry it.

When it reads cached data, such an SDK SHALL load the entries of both fields and choose each entry's evaluator by that entry's own `filters.version`, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines, whichever field holds it. Cached data without `flags_v2` loads as a snapshot without config version 2 flags: those keys have no local definition, so a single read fetches them remotely, as it does any key without a local definition. The reader SHALL treat a `flags_v2` that is `null`, or that is not a list, as omitted, because a cache provider's serializer can write an absent list as `null`. Cached data with an empty `flags` and a non-empty `flags_v2` is a loaded snapshot of those entries, not an empty cache.

When such an SDK installs definitions that it read from the cache, and they are not the definitions that its stored ETag validates, it SHALL drop that ETag, so that its next definitions request carries no `If-None-Match`. It MAY keep the ETag when it installs the definitions that the ETag validates. If it kept the ETag of other definitions, a `304` would keep the cached ones, such as a snapshot without config version 2 flags that an older release wrote, until the project's flags next change.

An SDK release that does not request the version 2 feed reads only `flags`, also in a worker that only reads the cache and never sends a definitions request itself. It therefore never receives a config version 2 document from data that a newer SDK wrote, and a provider that drops fields it does not know loses only the config version 2 flags. A release reads `flags_v2` only once it also requests the version 2 feed, so the ETag rule above covers every reader of `flags_v2`.

Why: several SDK releases can share one cache. An SDK without a config version 2 evaluator that found a config version 2 document in `flags` would return `false` for that flag as a local result, with no fallback. A release that read `flags_v2` but polled the legacy feed could keep a config version 2 flag after it changed: the legacy feed leaves the flag out, so its ETag stays the same and the release's conditional request gets `304`.

#### Scenario: The writer keeps config version 2 entries out of flags (@server)
- **GIVEN** an SDK with `flag-rules-v2-local-evaluation` fetched a version 2 feed with the config version 1 flag "legacy-banner", the config version 2 flag "layout-preview" and the config version 3 flag "future-config-version"
- **WHEN** it hands the definitions to its external flag definition cache provider
- **THEN** the cached `flags` field holds only "legacy-banner"
- **AND** the cached `flags_v2` field holds "layout-preview" and "future-config-version", in that order
- **AND** `group_type_mapping`, `cohorts`, `minimal_flag_called_events` and `property_matching_version` are cached as before

#### Scenario: A reader that does not request the version 2 feed sees only config version 1 flags (@server)
- **GIVEN** cached data with "legacy-banner" in `flags` and "layout-preview" in `flags_v2`
- **WHEN** an SDK that does not request the version 2 feed reads it with the fetch-decision operation returning false
- **THEN** it loads "legacy-banner" and has no local definition for "layout-preview"
- **AND** a single read of "layout-preview" fetches it remotely and does not return `false` as a local result

#### Scenario: A newer reader loads both fields (@server)
- **GIVEN** cached data with "legacy-banner" in `flags` and "layout-preview" in `flags_v2`
- **WHEN** an SDK with `flag-rules-v2-local-evaluation` reads it with the fetch-decision operation returning false
- **THEN** it evaluates "legacy-banner" with the config version 1 rules and "layout-preview" with the config version 2 evaluator
- **AND** no direct flag definition API request is sent

#### Scenario Outline: Cached data without flags_v2 has no config version 2 flags (@server)
- **GIVEN** cached data with "legacy-banner" in `flags` and <flags_v2>
- **WHEN** an SDK with `flag-rules-v2-local-evaluation` reads it
- **THEN** it loads "legacy-banner"
- **AND** a single read of "layout-preview" fetches it remotely

  | flags_v2 |
  | no `flags_v2`, as an older SDK writes it |
  | `flags_v2` set to `null` |

#### Scenario: Definitions read from the cache drop the ETag of other definitions (@server)
- **GIVEN** an SDK with `flag-rules-v2-local-evaluation` fetched a version 2 feed with ETag `W/"definitions-v2"` that holds "legacy-banner" and "layout-preview"
- **AND** it then read cached data with "legacy-banner" in `flags` and no `flags_v2`, with the fetch-decision operation returning false
- **WHEN** it sends its next definitions request
- **THEN** the request carries no `If-None-Match`

#### Scenario: Cached data with only config version 2 entries is loaded (@server)
- **GIVEN** cached data with an empty `flags` list and "layout-preview" in `flags_v2`
- **WHEN** an SDK with `flag-rules-v2-local-evaluation` reads it with the fetch-decision operation returning false
- **THEN** it evaluates "layout-preview" with the config version 2 evaluator
- **AND** no direct flag definition API request is sent

### Requirement: Local-evaluation auth options

A server SDK SHALL load local-evaluation definitions directly from PostHog only with privileged local-evaluation auth. Privileged local-evaluation auth is one of:

- a personal API key, or a project secret key where the SDK accepts one, sent as the SDK sends it today
- workload identity, where the SDK offers it, which `workload-identity` defines: the SDK exchanges the platform's OIDC token for a short-lived PostHog workload token and sends it as `Authorization: Bearer {token}` on definitions requests

An external flag definition cache provider is the third way to get definitions, and needs no privileged auth to read them (see "External flag definition cache providers").

In an SDK that offers workload identity, workload identity SHALL count as privileged local-evaluation auth wherever this capability speaks of it. Workload identity and a personal API key or a project secret key SHALL NOT both be configured, as "Workload identity configuration errors" in `workload-identity` requires. With workload identity, a failed token exchange SHALL follow "A failed exchange never stops flag evaluation" in `workload-identity`, and a `401` on a definitions request sent with a workload token SHALL follow "Unauthorized definitions responses" there. Neither SHALL clear loaded definitions as an invalid-key condition would, and neither SHALL stop background polling or change its schedule.

#### Scenario: Workload identity loads definitions without a personal API key, where supported
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** the mock token endpoint will issue workload token "workload-token-1" expiring in 3600 seconds
- **AND** the mock server will return flag definitions:
  | key     | active | rollout |
  | beta-ui | true   | 100     |
- **WHEN** the flag definition loader refreshes
- **THEN** local feature flag definitions should include flag "beta-ui"
- **AND** the flag definitions request header "Authorization" should equal "Bearer workload-token-1"

#### Scenario: A failed exchange keeps the loaded definitions, where supported
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and workload identity for project "12345" with a file token source
- **AND** local feature flag definitions include flag "beta-ui"
- **AND** the mock token endpoint will refuse every exchange with status 400 and error code "workload_no_matching_policy"
- **WHEN** the SDK clock advances by "2 hours"
- **AND** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** the SDK should not record a flag definition authorization error
- **AND** the refresh should not throw

### Requirement: Definition snapshots retain the project's timezone

The loader SHALL deserialize the definitions response's top-level `timezone`, the IANA name of the project's timezone that the flags service reads dates in, such as `Europe/Oslo`, and retain it with the complete definition snapshot under the replacement, preservation and state-change rules that "Definition snapshots retain the property matching version" gives the matching version. The flags service sends it in the legacy and the version 2 feed. Older servers and older cached data leave it out, and a snapshot from a response or cache entry without it has no timezone.

The SDK knows the project's timezone when the retained value is a non-empty string that its runtime resolves to a timezone. A missing `timezone`, `null`, another JSON type, an empty string, or a name that the runtime cannot resolve is an unknown timezone. An unknown timezone SHALL NOT fail the load or a cache read.

In data that the SDK hands to an external flag definition cache provider or another supported definition store, the SDK SHALL write the feed's `timezone` value unchanged in a top-level field named `timezone`, and SHALL omit the field when the feed had none. A reader SHALL take a cached `timezone` as the feed's.

Why: an SDK reads dates without an offset in this timezone, so a snapshot and its timezone must stay paired across refreshes and shared caches.

#### Scenario: The cache round-trips the project's timezone (@server)
- **GIVEN** an SDK fetched definitions whose feed has `timezone` "Europe/Oslo"
- **WHEN** it hands them to its external flag definition cache provider, and another instance reads them with the fetch-decision operation returning false
- **THEN** the cached data has `timezone` "Europe/Oslo"
- **AND** the second instance reads dates without an offset in Europe/Oslo, without a direct flag definition API request

#### Scenario: Cached data without a timezone has none (@server)
- **GIVEN** cached data without `timezone`, as an older SDK writes it
- **WHEN** an SDK that reads the timezone loads it, after a snapshot that had `timezone` "Europe/Oslo"
- **THEN** the loaded snapshot has no timezone
- **AND** a config version 2 date that needs a timezone is not decided locally

#### Scenario: A refresh that keeps the definitions keeps their timezone (@server)
- **GIVEN** definitions with `timezone` "Europe/Oslo" and ETag `current` are loaded
- **WHEN** the next refresh returns `304`, fails with `503`, or reads an empty provider cache
- **THEN** the definitions and the timezone "Europe/Oslo" remain paired and usable

#### Scenario: A timezone change alone replaces the snapshot (@server)
- **GIVEN** definitions with `timezone` "UTC" are loaded and a date flag was evaluated with them
- **WHEN** otherwise identical definitions are refreshed with `timezone` "Europe/Oslo"
- **THEN** the next local evaluation of the date flag reads dates without an offset in Europe/Oslo

### Requirement: Definition polling interval default and minimum

A server SDK that polls for local-evaluation flag definitions SHALL poll every 30 seconds when the caller omits the polling-interval option.

The minimum polling interval SHALL be 5 seconds. When the caller configures an interval below 5 seconds that is not the disabled setting from "Automatic definition polling can be disabled", the SDK SHALL poll every 5 seconds instead and SHALL log a warning that names the configured value and the 5-second minimum. The warning SHALL be logged once, when the option is applied, not on every poll, and SHALL be visible without debug logging. A negative interval is below the minimum, apart from the platform "infinite" duration allowed in "Automatic definition polling can be disabled". A configured interval of 5 seconds or more SHALL be used as given, except that an SDK whose timer cannot hold the configured delay MAY lower it to the longest delay the timer supports, logging a warning that names the configured value and the delay used. For example, JavaScript's `setTimeout` runs a delay above 2147483647 ms almost at once, so posthog-node lowers such an interval to 2147483647 ms.

An SDK that lets the caller compute each next poll delay (for example Go's `NextFeatureFlagsPollingTick`) SHALL apply the same 5-second minimum to each computed delay. It SHALL log the warning the first time it raises a computed delay, and not again for later delays. The disabled setting from "Automatic definition polling can be disabled" SHALL take precedence over the callback: while polling is disabled, the SDK SHALL NOT call it or schedule a poll from it.

The minimum applies to the recurring poll schedule. It SHALL NOT throttle an explicit manual refresh, and it does not change existing quota, auth or error backoff, which MAY wait longer than the configured interval.

Why: PostHog tracks definition polling per key and source, and polling more often than every few seconds adds load without making flags noticeably fresher. A floor that clamps with a warning, instead of rejecting the value, keeps a misconfigured SDK starting and evaluating flags.

#### Scenario: Omitted polling interval polls every 30 seconds
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** no flag definition polling interval is configured
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "29 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions

#### Scenario: An interval below the minimum is raised to 5 seconds with a warning
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "1 second"
- **AND** the SDK has finished its initial flag definition load
- **THEN** the SDK should log a warning that the flag definition polling interval was raised to 5 seconds
- **WHEN** the SDK clock advances by "4 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions

#### Scenario: A negative interval is raised to 5 seconds with a warning
- **GIVEN** the SDK's polling-interval option can hold a negative value
- **AND** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "-1 second"
- **AND** the SDK has finished its initial flag definition load
- **THEN** the SDK should log a warning that the flag definition polling interval was raised to 5 seconds
- **WHEN** the SDK clock advances by "4 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions

#### Scenario: A per-poll delay below the minimum is raised to 5 seconds
- **GIVEN** the SDK lets the caller compute each next poll delay
- **AND** the SDK is initialized with token "test-token", local evaluation enabled, and a delay callback that returns "1 second"
- **AND** the SDK has finished its initial flag definition load
- **THEN** the SDK should log a warning that the flag definition polling delay was raised to 5 seconds
- **WHEN** the SDK clock advances by "4 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions
- **WHEN** the SDK clock advances by "5 seconds"
- **THEN** the flag definition loader should request fresh definitions
- **AND** the SDK should have logged the polling delay warning only once

#### Scenario: The disabled setting takes precedence over a per-poll delay callback
- **GIVEN** the SDK lets the caller compute each next poll delay
- **AND** the SDK is initialized with token "test-token", local evaluation enabled, a delay callback that returns "10 seconds", and flag definition polling explicitly disabled
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "30 minutes"
- **THEN** the flag definition loader should not request fresh definitions
- **AND** the delay callback should not have been called

#### Scenario: An interval at or above the minimum is used as given
- **GIVEN** the SDK is initialized with token "test-token" and local evaluation enabled
- **AND** the flag definition polling interval is "10 seconds"
- **AND** the SDK has finished its initial flag definition load
- **WHEN** the SDK clock advances by "9 seconds"
- **THEN** the flag definition loader should not request fresh definitions
- **WHEN** the SDK clock advances by "1 second"
- **THEN** the flag definition loader should request fresh definitions
- **AND** the SDK should not log a flag definition polling interval warning

