## MODIFIED Requirements

### Requirement: External flag definition cache providers

The SDK SHALL treat an external flag definition cache provider as the canonical extension point for sharing local-evaluation flag definitions across distributed or stateless SDK instances. Implementations MAY adapt provider type names, method names, and return types to platform idioms, but the provider contract SHALL preserve these operations and outcomes:

- retrieve cached flag definition data, returning data or an absent value when the shared cache is empty
- decide whether the current SDK instance should fetch fresh definitions from PostHog
- receive freshly fetched definitions after a successful PostHog API load so they can be stored in the shared cache
- clean up provider resources during SDK shutdown

The cached data SHALL contain the complete local-evaluation definition set: feature flag definitions, group type mapping, cohort definitions, and the top-level `property_matching_version` associated with that snapshot. Older cached data omitting the version SHALL load as legacy; freshly hydrated data omitting it SHALL NOT inherit a previous v2 selector. Every supported provider representation, API projection, on-disk cache, or database-backed definition store SHALL retain the version together with the rules on serialization and hydration. This requirement does not require adding a new cache backend. SDKs MAY expose this as typed data, JSON-compatible maps, or equivalent structures. Shared cache payload field names SHALL use snake_case, matching the flag-definitions endpoint, including `flags`, `group_type_mapping`, `cohorts`, `minimal_flag_called_events`, `minimal_flag_called_events_keep`, and `property_matching_version`. SDKs SHALL write and read these canonical field names so that definitions can be shared across SDKs without renaming payload fields. When fetched definitions carry a valid `minimal_flag_called_events_keep`, as `feature-flag-called-tracker`, "Per-team keep list for minimal flag-called events" defines it, the cached data SHALL carry it unchanged. When the list is absent or invalid, the SDK SHALL leave the field out of the cached data. Cached data without a valid list SHALL load with no keep list. The cached `minimal_flag_called_events` SHALL be `true` only when the fetched field is exactly `true`. When only the keep list turned the gate on, the SDK SHALL NOT write `true`, because an SDK that predates the list would then minimize without it.

When the SDK installs definitions that it read from the cache, and their `minimal_flag_called_events` or `minimal_flag_called_events_keep` differs from the definitions that its stored ETag validates, it SHALL drop that ETag, so that its next definitions request carries no `If-None-Match`. This includes cached data without a list that an older SDK wrote. If the SDK kept the ETag, a `304` would keep the cached gate and list until the project's definitions next change. An SDK that compares definitions by a fingerprint SHALL include both fields in it.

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
- **GIVEN** one SDK has fetched definitions containing `flags`, `group_type_mapping`, `cohorts`, `minimal_flag_called_events`, `minimal_flag_called_events_keep`, and `property_matching_version`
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

#### Scenario: A keep list does not turn on the cached boolean (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation returns true
- **AND** the mock server will return flag definitions with `minimal_flag_called_events` false and `minimal_flag_called_events_keep` as `["environment"]`
- **WHEN** the flag definition loader refreshes
- **THEN** the cache provider should receive cache data with `minimal_flag_called_events_keep` as `["environment"]`
- **AND** that cache data should not carry `minimal_flag_called_events` as true

#### Scenario: Cached data with a keep list keeps the listed keys (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation returns false
- **AND** the cache provider returns cached data with `minimal_flag_called_events` false, `minimal_flag_called_events_keep` as `["environment"]`, and a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **AND** a super property "team" with value "growth" is registered
- **WHEN** the flag definition loader refreshes
- **AND** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** no direct flag definition API request should be sent
- **AND** the enqueued "$feature_flag_called" event properties should include:
  | property    | value   |
  | environment | staging |
- **AND** the enqueued event properties should not include "team"

#### Scenario Outline: Cached definitions with another keep list drop the stored ETag (@server)
- **GIVEN** an SDK fetched flag definitions with ETag `W/"defs-1"`, and <fetched fields>
- **AND** it then read cached data that differs only in its gate fields, with <cached fields>, with the fetch-decision operation returning false
- **WHEN** it sends its next definitions request
- **THEN** the request carries no `If-None-Match`

  | fetched fields | cached fields |
  | `minimal_flag_called_events` false and `minimal_flag_called_events_keep` as `["environment", "is_internal"]` | `minimal_flag_called_events` false and no `minimal_flag_called_events_keep` |
  | `minimal_flag_called_events` false and `minimal_flag_called_events_keep` as `["environment", "is_internal"]` | `minimal_flag_called_events` false and `minimal_flag_called_events_keep` as `["environment"]` |
  | `minimal_flag_called_events` false and no `minimal_flag_called_events_keep` | `minimal_flag_called_events` true and no `minimal_flag_called_events_keep` |

#### Scenario: An invalid keep list is left out of the cached data (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation returns true
- **AND** the mock server will return flag definitions with `minimal_flag_called_events` false and `minimal_flag_called_events_keep` as `["environment", 42]`
- **WHEN** the flag definition loader refreshes
- **THEN** the cache provider should receive cache data without `minimal_flag_called_events_keep`

#### Scenario: Cached data without a keep list loads with no keep list (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token", local evaluation enabled, and an external flag definition cache provider
- **AND** the cache provider fetch-decision operation returns false
- **AND** the cache provider returns cached data with `minimal_flag_called_events` true, no `minimal_flag_called_events_keep`, and a flag "beta-ui" with `has_experiment` false returning true
- **AND** a super property "environment" with value "staging" is registered
- **WHEN** the flag definition loader refreshes
- **AND** get feature flag "beta-ui" is called for distinct id "user-123"
- **THEN** the enqueued "$feature_flag_called" event should be minimized per the allowlist
- **AND** the enqueued event properties should not include "environment"

### Requirement: Shared definition caches keep config version 1 entries in `flags`

An SDK that requests the version 2 definitions feed (`flag-rules-v2-local-evaluation`) SHALL write only config version 1 entries, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines them, to the `flags` field of the data it hands to an external flag definition cache provider or another supported definition store. It SHALL write every other entry of the feed, in feed order, to a separate field named `flags_v2`, and SHALL omit `flags_v2` when there is no such entry. An entry whose `filters.version` is a boolean, a string or `null` therefore goes to `flags_v2`, and `true` is not `1`. The other fields of the cached data do not change. The SDK ignores the feed field `null_counts_as_not_set` for now, as "Loading the version 2 feed" in `flag-rules-v2-local-evaluation` says, so the cached data need not carry it.

When it reads cached data, such an SDK SHALL load the entries of both fields and choose each entry's evaluator by that entry's own `filters.version`, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines, whichever field holds it. Cached data without `flags_v2` loads as a snapshot without config version 2 flags: those keys have no local definition, so a single read fetches them remotely, as it does any key without a local definition. The reader SHALL treat a `flags_v2` that is `null`, or that is not a list, as omitted, because a cache provider's serializer can write an absent list as `null`. Cached data with an empty `flags` and a non-empty `flags_v2` is a loaded snapshot of those entries, not an empty cache.

When such an SDK installs definitions that it read from the cache, and they are not the definitions that its stored ETag validates, it SHALL drop that ETag, so that its next definitions request carries no `If-None-Match`. It MAY keep the ETag when it installs the definitions that the ETag validates. If it kept the ETag of other definitions, a `304` would keep the cached ones, such as a snapshot without config version 2 flags that an older release wrote, until the project's flags next change.

An SDK release that does not request the version 2 feed reads only `flags`, also in a worker that only reads the cache and never sends a definitions request itself. It therefore never receives a config version 2 document from data that a newer SDK wrote, and a provider that drops fields it does not know loses only the config version 2 flags. A release reads `flags_v2` only once it also requests the version 2 feed, so the ETag rule above covers every reader of `flags_v2`.

Why: several SDK releases can share one cache. An SDK without a config version 2 evaluator that found a config version 2 document in `flags` would return `false` for that flag as a local result, with no fallback. A release that read `flags_v2` but polled the legacy feed could keep a config version 2 flag after it changed: the legacy feed leaves the flag out, so its ETag stays the same and the release's conditional request gets `304`.

#### Scenario: The writer keeps config version 2 entries out of flags (@server)
- **GIVEN** an SDK with `flag-rules-v2-local-evaluation` fetched a version 2 feed with the config version 1 flag "legacy-banner", the config version 2 flag "layout-preview", the config version 3 flag "future-config-version", `minimal_flag_called_events` false, and `minimal_flag_called_events_keep` as `["environment"]`
- **WHEN** it hands the definitions to its external flag definition cache provider
- **THEN** the cached `flags` field holds only "legacy-banner"
- **AND** the cached `flags_v2` field holds "layout-preview" and "future-config-version", in that order
- **AND** `group_type_mapping`, `cohorts`, `minimal_flag_called_events`, `minimal_flag_called_events_keep` and `property_matching_version` are cached as before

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
