# Remote Config Specification

## Purpose

`remote-config` is the internal component that fetches and caches project-level configuration from PostHog that is **not just event data**, such as:

- whether feature flags exist and should be preloaded
- session replay configuration
- surveys configuration
- error tracking configuration
- capture-performance/network-timing configuration
- related auxiliary settings returned alongside flags/config responses

It is the bridge between remote project settings and local SDK behavior.

## Applicability

`both` — applies to client and server SDKs that implement project remote configuration. It does not require SDKs without this capability to add it. Each SDK applies only the configuration for features it supports.

## Public signature(s)

No single public API.

Typical internal operations look like:

```ts
reloadRemoteConfig(callback?): void | Promise<RemoteConfig | undefined>
getRemoteConfig(): RemoteConfig | undefined
processRemoteConfig(response): void
clear(): void
```

In js-core-based SDKs, remote config is partially intertwined with feature-flag loading because the flags response can also carry config fields.

## Behavior

1. **Fetch project config from a dedicated config endpoint.** The remote-config manager calls a config/asset endpoint rather than the normal event-ingestion endpoint.
2. **Cache the fetched config locally.** Successful responses are persisted so the SDK can rehydrate settings on startup before fresh network fetches complete.
3. **Apply config to local SDK features.** Depending on the response, the manager updates internal state for:
   - session replay
   - surveys
   - error tracking
   - capture performance / network timing
   - feature-flag bootstrapping decisions
4. **Optionally trigger feature-flag loading.** If the remote config says feature flags exist and preloading is enabled, the manager kicks off or coordinates a flags load using the current identity/group context.
5. **Notify dependents after config changes.** Integrations and listeners are informed when remote config has been loaded/applied so they can enable/disable behavior.
6. **Allow wrapper SDKs to configure and observe an underlying remote-config manager without owning the fetch path.** Flutter forwards remote-config-relevant setup options like `preloadFeatureFlags`, `sendFeatureFlagEvent`, `sessionReplay`, `sessionReplayConfig`, `surveys`, and `errorTrackingConfig` to the native SDKs, and exposes the `Posthog().onFeatureFlags(callback)` listener as its main callback surface rather than a first-class remote-config API.
7. **Prefer cached values when needed.** On startup, the manager may preload cached remote config into memory so dependent integrations can make early decisions before the network returns.
8. **Avoid duplicate in-flight loads.** Concurrent remote-config fetches are typically deduplicated or ignored while one is already in progress.
9. **Clear config on reset or teardown when user-scoped data must be invalidated.** Cached remote-config-derived state may be removed as part of reset/clear flows, except project-scoped replay masking (see session-replay-privacy).

## State & lifecycle

### State read

- current distinct id / anonymous id / groups when remote config decides whether to load flags next
- cached remote config from persistent storage
- cached feature flags when processing config that depends on current flag values (for example replay gating)
- local SDK feature toggles that are combined with remote config

### State written

- cached remote config payload
- derived caches for surveys/session replay/error tracking/capture performance
- in-memory "loading" flags
- callbacks/listener notifications

### Lifecycle behavior

- Remote config is often preloaded during SDK startup.
- Cached values may be applied before the first network fetch completes.
- Fresh network responses replace cached config and may immediately enable/disable integrations.
- Reset/clear flows remove remote-config-derived caches to avoid stale behavior after identity changes, except project-scoped replay masking (see session-replay-privacy).
- Wrapper SDKs may treat remote config as part of setup rather than as an explicit user-facing subsystem. Flutter configures remote-config-relevant options up front and then reacts to underlying feature-flag/config updates through native notifications or browser callbacks.

## Error handling

- Remote-config fetch failures are logged and treated as recoverable.
- If cached config exists, the SDK may continue operating from that stale value.
- Malformed response fields are ignored or cleared feature-by-feature rather than crashing the SDK.
- Duplicate concurrent reload requests are commonly ignored instead of queued with full callback fanout, depending on implementation.

## Concurrency & ordering guarantees

- Remote-config state is guarded by locks, serialized dispatch queues/executors, or promise deduplication.
- Only one remote-config fetch should be in flight per instance in normal operation.
- Dependent callbacks are invoked after config has been persisted/applied for that cycle.
- If a flags load is triggered from remote config, integrations should treat the combined cycle as eventually consistent: config may apply first, with flags arriving immediately after.

## Interactions

- **feature-flag-cache / reload-feature-flags** — remote config may trigger flag loading and may also reuse fields carried on the flags response.
- **session replay** — replay enablement, sample rate, endpoint, and plugin behavior may be driven by remote config.
- **surveys** — surveys are fetched/cleared from remote config payloads in native SDKs.
- **error tracking / capture performance** — remote config gates whether those subsystems should run.
- **wrapper setup surfaces** — Flutter maps Dart config fields onto the native/browser SDKs' remote-config-relevant options and observes resulting updates through `onFeatureFlags` / native notifications.
- **persistent-storage** — caches remote config and derived config slices across restarts.
- **reset** — clears remote-config-derived user-scoped caches in audited client SDKs, except project-scoped replay masking (see session-replay-privacy).

## Requirements

### Requirement: Canonical remote-config behavior

The SDK SHALL implement the canonical `remote-config` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Remote config fetch applies feature settings
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server will return remote config:
  | setting                 | value |
  | session_replay_enabled  | true  |
  | surveys_enabled         | true  |
  | feature_flags_available | true  |
- **WHEN** remote config is reloaded
- **THEN** cached remote config should include setting "session_replay_enabled" with value "true"
- **AND** remote config listeners should be notified

#### Scenario: Remote config can trigger feature flag loading
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** the mock server will return remote config:
  | setting                 | value |
  | feature_flags_available | true  |
- **WHEN** remote config is reloaded
- **AND** pending SDK tasks are run
- **THEN** a feature flag request should be sent

#### Scenario: Remote config failure falls back to cached config
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached remote config includes setting "session_replay_enabled" with value "true"
- **AND** the mock server will fail the next remote config request with status 503
- **WHEN** remote config is reloaded
- **THEN** cached remote config should still include setting "session_replay_enabled" with value "true"
- **AND** the call should not throw

### Requirement: Project remote-config HTTP request

When an SDK that implements project remote configuration fetches the JSON representation of project remote configuration, it SHALL send `GET {assetBase}/array/{projectKey}/config` with no request body. `{projectKey}` SHALL be the public project token configured at SDK initialization, not a personal API key or secret key. The endpoint SHALL NOT require a personal API key, secret key, or SDK-generated bearer Authorization header. Caller-configured headers for a reverse proxy remain permitted.

The request SHALL NOT require user identity, groups, or person properties. These belong to feature-flag evaluation, not this project-level configuration fetch. This contract does not mandate a request `Content-Type` header for the bodyless GET; SDKs can retain existing JSON or platform headers.

#### Scenario: Fetch project configuration without user credentials
- **GIVEN** an SDK that implements project remote configuration initialized with project token `phc_test`
- **WHEN** it fetches the JSON project configuration
- **THEN** it sends a GET request to `/array/phc_test/config` on the resolved asset base
- **AND** the request has no body and requires neither a personal API key nor a secret key
- **AND** the SDK does not add user identity or person/group properties to the request

### Requirement: Remote-config asset host selection

For the standard normalized PostHog Cloud ingestion bases, the SDK SHALL resolve the asset base as follows:

| Configured ingestion base | Asset base |
| --- | --- |
| `https://us.i.posthog.com` | `https://us-assets.i.posthog.com` |
| `https://eu.i.posthog.com` | `https://eu-assets.i.posthog.com` |

For a custom host, reverse proxy, or self-hosted deployment, the SDK SHALL preserve the configured base rather than substituting a PostHog Cloud asset host. An existing configured base-path prefix SHALL be preserved when appending `/array/{projectKey}/config`. Existing SDK host normalization can occur before these rules.

#### Scenario: US Cloud uses the US asset host
- **GIVEN** the configured host is `https://us.i.posthog.com`
- **WHEN** the SDK fetches JSON remote configuration for `phc_test`
- **THEN** the request URL is `https://us-assets.i.posthog.com/array/phc_test/config`

#### Scenario: EU Cloud uses the EU asset host
- **GIVEN** the configured host is `https://eu.i.posthog.com`
- **WHEN** the SDK fetches JSON remote configuration for `phc_test`
- **THEN** the request URL is `https://eu-assets.i.posthog.com/array/phc_test/config`

#### Scenario: Reverse proxy base path is preserved
- **GIVEN** the configured host is `https://analytics.example.com/posthog`
- **WHEN** the SDK fetches JSON remote configuration for `phc_test`
- **THEN** the request URL is `https://analytics.example.com/posthog/array/phc_test/config`

### Requirement: Remote-config JSON wire representation

The SDK SHALL parse a successful JSON response as a top-level project-configuration object, not an event-ingestion envelope or a map of evaluated flag values. It SHALL tolerate unknown fields and optional fields absent from the response. Malformed fields and fetch failures remain subject to this capability's existing error-handling rules.

Common optional wire fields include:

| Field | Representation | Meaning |
| --- | --- | --- |
| `hasFeatureFlags` | boolean | Whether the project has active flags; informs whether to preload flags |
| `sessionRecording` | boolean or object | Session replay configuration |
| `surveys` | boolean or array | Survey availability or definitions |
| `errorTracking` | boolean or object | Error tracking configuration |
| `capturePerformance` | boolean or object | Performance/network timing configuration |
| `supportedCompression` | array of strings | Advertised compression formats |
| `quotaLimited` | array of strings | Billing resources whose quota the project has exhausted; the values the server sends today are `recordings` and `feature_flags` |

`quotaLimited` is absent when no quota is exhausted. The project config response currently lists only `recordings`, and the server sets `sessionRecording` to `false` in the same response, so an SDK does not need a second replay gate from this field. The flags response carries the same field and can list `feature_flags`, `recordings`, or both. An SDK that reads the field SHALL ignore values it does not recognize.

This is not an exhaustive schema and does not require every SDK to implement every product. Nested replay/survey/error-tracking settings retain their product-specific semantics. Conceptual acceptance settings such as `session_replay_enabled` and `feature_flags_available` SHALL NOT be treated as actual JSON wire field names.

#### Scenario: Parse real wire fields and tolerate extensions
- **GIVEN** the JSON endpoint returns HTTP 200 with `{"hasFeatureFlags":false,"sessionRecording":false,"surveys":false,"quotaLimited":["recordings","futureResource"],"futureSetting":{"enabled":true}}`
- **WHEN** the SDK processes the response
- **THEN** it recognizes the supported project settings using their wire names
- **AND** the unknown `futureSetting` field does not prevent applying those settings
- **AND** the unknown `futureResource` value in `quotaLimited` is ignored
- **AND** absent optional fields do not make the response invalid

### Requirement: Project configuration delivery and scope

This HTTP contract SHALL apply to all client and server SDKs that implement project remote configuration. It SHALL NOT require SDKs without this capability to implement it. SDKs SHALL apply configuration only for features they support.

Browser SDKs SHALL remain permitted to consume project configuration embedded in a token-specific loader or delivered through `/array/{projectKey}/config.js` instead of issuing a redundant JSON GET. The script response is JavaScript, not the JSON representation specified above. These alternatives do not require non-browser SDKs to execute JavaScript.

#### Scenario: Browser already has project configuration
- **GIVEN** the browser SDK has valid preloaded project configuration from its token-specific loader
- **WHEN** it initializes its remote-config subsystem
- **THEN** it can apply that configuration without requesting `/array/{projectKey}/config`

### Requirement: Retry the first project configuration load until it succeeds

A client SDK that fetches project remote configuration at initialization and observes app lifecycle and network reachability (`posthog-ios`, `posthog-android`, and hybrid SDKs over them) SHALL keep requesting project configuration until one request succeeds in the process. Until then it SHALL request it again when:

- the network becomes reachable, or
- the app becomes active (comes to the foreground).

The SDK SHALL send at most one request per such event, and only after an attempt has failed: the request made at initialization is not a retry, and an SDK that has never failed SHALL NOT request configuration from these events. It SHALL NOT start a retry while a request is in flight, and it MAY skip one while the platform reports the device offline. This spec requires no timer and no backoff; the two events above are the only triggers.

A retry SHALL follow the same path as the load at initialization: it applies the configuration it receives, triggers feature-flag loading on the same terms, and notifies remote-config and feature-flag listeners for every attempt, including the error state of a failed attempt that `on-feature-flags` requires. A listener SHALL NOT be able to tell a retry from the first load by the notifications it receives.

The "a configuration has succeeded" marker SHALL be process-scoped. After the first success the SDK SHALL stop retrying, and clearing user-scoped state (reset, or clearing remote-config-derived caches) SHALL NOT revive the retries, because the marker records what this process observed rather than anything about the current person.

A failed attempt SHALL NOT count as a loaded configuration for a consumer that distinguishes the first applied configuration from a later one. Session replay gated by a linked flag SHALL treat a configuration as a later one only once feature flags have loaded after a live configuration was applied. Otherwise a retry that succeeds reads a flag that has not loaded yet as a mid-session disable and stops recording for the rest of the process.

Browser SDKs are out of scope: they take project configuration from the token-specific loader (see "Project configuration delivery and scope") and have no event of this shape. Server SDKs are out of scope.

Why: on a first launch nothing is cached, so the single request made at initialization is the only source of the session replay, surveys and error tracking settings. An app launched offline, or in the background with no network, lost those features for the whole process even after the user opened it with a working network.

#### Scenario: A failed first configuration load is requested again when the app becomes active (@client)
- **GIVEN** a client SDK initialized with no cached project configuration
- **AND** its project configuration request at initialization failed
- **WHEN** the app becomes active
- **THEN** the SDK sends one project configuration request
- **AND** the configuration it receives is applied as the load at initialization would have applied it

#### Scenario: A failed first configuration load is requested again when the network comes back (@client)
- **GIVEN** a client SDK initialized with no cached project configuration
- **AND** its project configuration request at initialization failed because the device was offline
- **WHEN** the network becomes reachable
- **THEN** the SDK sends one project configuration request

#### Scenario: Session replay starts after a successful retry (@client)
- **GIVEN** a client SDK whose project configuration request at initialization failed, so session replay has not started
- **AND** the project enables session replay, gated by a linked feature flag that matches the current person
- **WHEN** the app becomes active and the retried request succeeds
- **AND** feature flags load after that configuration was applied
- **THEN** session replay starts
- **AND** the SDK does not treat the retried configuration as a mid-session disable of a recording in progress

#### Scenario: A configuration that already loaded is not requested again (@client)
- **GIVEN** a client SDK whose project configuration request at initialization succeeded
- **WHEN** the app becomes active and the network becomes reachable
- **THEN** the SDK sends no further project configuration request

#### Scenario: Each trigger sends at most one request (@client)
- **GIVEN** a client SDK whose project configuration request at initialization failed
- **WHEN** the app becomes active twice while the first retry is still in flight
- **THEN** the SDK has one project configuration request in flight
- **AND** it sends the next one only after that request has settled and another trigger fires

#### Scenario: A retry notifies feature flag listeners like the first load (@client)
- **GIVEN** a client SDK whose project configuration request at initialization failed, with a registered feature flag listener
- **WHEN** the app becomes active and the retried request also fails
- **THEN** the listener is notified with the error state that a failed load at initialization reports
- **AND** a later retry that succeeds notifies the listener without that error state

#### Scenario: Clearing user-scoped state does not revive the retries (@client)
- **GIVEN** a client SDK whose project configuration request has succeeded once in this process
- **WHEN** the SDK clears its user-scoped state and the app becomes active
- **THEN** the SDK sends no project configuration request from that event
