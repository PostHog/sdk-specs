## ADDED Requirements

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
- **AND** the mock token endpoint will refuse every exchange with error code "workload_no_matching_policy"
- **WHEN** the SDK clock advances by "2 hours"
- **AND** the flag definition loader refreshes
- **THEN** local feature flag definitions should still include flag "beta-ui"
- **AND** the SDK should not record a flag definition authorization error
- **AND** the refresh should not throw

## MODIFIED Requirements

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

### Requirement: Awaiting a manual definition refresh

A server SDK MAY expose a manual local-evaluation definition refresh whose completion the caller can observe: an awaited call, a returned promise or future, or a returned error. An SDK that exposes one SHALL complete it only once the refresh has finished and the definitions local evaluation reads are the ones that refresh produced. Scheduling the fetch and returning SHALL NOT count as completion. An SDK MAY keep a separate schedule-and-return refresh surface alongside it, provided the two are distinct named surfaces.

A refresh surface that can report an outcome SHALL report the failure that kept the fetched definitions from being published (an unsuccessful status, a quota-limited definitions response, or a body the SDK cannot decode), and SHALL NOT report success for it. With workload identity, a refresh that sent no definitions request because it had no valid workload token and could not get one SHALL report that failure too. A refresh whose definitions request succeeded with a cached workload token SHALL report success even when a token exchange failed during it (see "A failed exchange never stops flag evaluation" in `workload-identity`). A failed refresh SHALL preserve the loaded definitions, except where this capability's existing quota or auth policy clears them. Reporting a failure SHALL NOT by itself stop the background poll loop or change its schedule.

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
