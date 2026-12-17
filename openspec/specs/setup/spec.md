# Setup Specification

## Purpose

`setup` initializes a client SDK instance so it can begin persisting state, enriching events, loading feature/config state, and sending analytics to PostHog.

This is the entry point that turns a configured-but-inactive SDK into a usable runtime instance.

Depending on the SDK, setup may:

- validate and store API/host configuration
- create persistence/storage backends
- create transport, queue, retry, and session components
- restore cached identity / flags / config state
- start lifecycle hooks, workers, or timers
- preload feature flags, remote config, surveys, replay, or error tracking integrations

## Applicability

`client` — this is a client-side initialization surface. Server SDKs generally use constructors or per-call clients, but the audited behavior here is the long-lived client/mobile/browser setup path.

## Public signatures

### Canonical client signature

```ts
setup(config: ClientSetupConfig): void | Promise<void> | Client
```

Where `ClientSetupConfig` contains the project token plus runtime options such as host, persistence, batching, privacy, feature flags, replay, surveys, debugging, and integration settings.

### Surface variants

- **browser:** `posthog.init(token, config?, name?) -> PostHog`
- **react-native:** `new PostHog(projectToken, options?) -> PostHog`, with async readiness continuing after construction (`ready(): Promise<void>`)
- **iOS:** `setup(config)`
- **Android:** `setup(config)`
- **Flutter:** `setup(config): Future<void>`
- **Unity:** `PostHogSDK.Setup(config)` / `PostHog.Setup(config)`

The configuration object names the project credential `projectToken` on iOS, Android, Flutter, KMP, and React Native (and `ProjectToken` in the .NET server SDK's options). React Native's `PostHogProvider` takes a `projectToken` prop; 4.x also accepts `apiKey` as a deprecated alias that loses to `projectToken` when both are set, and 5.0 removes it. One client SDK has not adopted the name yet: Unity's `PostHogConfig` and `PostHogSettings` expose `ApiKey`. Browser `init(token, …)` and the React Native `new PostHog(projectToken, options?)` constructor take the token positionally, so their parameter name is not part of the contract.

`setup` is the canonical name here because it is the dominant public naming across the native/mobile SDKs, even though browser uses `init(...)` and React Native commonly uses a constructor/provider surface.

## Behavior

1. **Validate required configuration.**
   - The SDK requires a project token and accepts a host plus optional runtime settings.
   - iOS, Android, Flutter, and React Native trim leading and trailing whitespace from the configured value before storing it.
   - Invalid or missing config is handled SDK-specifically: some SDKs log and no-op, while others throw on obviously invalid input.
2. **Prevent accidental double initialization.**
   - Most audited SDKs treat repeated setup of the same singleton/instance as a no-op with logging/warnings.
   - Browser is the main exception: it can also initialize distinct named instances via `init(token, config, name)`.
3. **Store config and establish initial diagnostic state.**
   - Setup records the chosen config and often applies initial debug/logging settings immediately.
4. **Initialize or bind core subsystems.**
   - Common components created during setup include persistence/storage, HTTP/API transport, event queues, retry state, session state, remote-config/feature-flag managers, and identity helpers.
   - Wrapper SDKs may delegate this work to an underlying platform SDK instead of owning every component directly.
5. **Restore persisted local state.**
   - Setup commonly reloads previously-stored identity, consent/opt-out state, super properties, cached feature flags, or cached remote config so early calls use consistent local state.
   - Restoring identity checks the stored distinct id: a stored value the SDK cannot use as an identifier is replaced with a new anonymous id rather than restored (see **Setup replaces a stored distinct id it cannot use**).
6. **Start runtime workers and lifecycle hooks.**
   - Queues, timers, background/foreground hooks, session managers, flush-on-background hooks, or callback wiring are activated.
7. **Activate optional integrations and preload work.**
   - Depending on configuration, setup may start or schedule remote config loads, feature-flag preloads, surveys, replay, and error tracking integrations.
   - Some SDKs gate integration installation on current opt-out state.
8. **Expose a usable client, though full readiness may lag.**
   - Some SDKs are effectively ready when setup returns.
   - Others continue asynchronous initialization after the public call returns. React Native continues through storage preload and follow-up remote-config/flag work, and browser finishes certain steps in its later `_loaded()` path.
   - Flutter Web is a special wrapper case: its `setup(config)` binds callbacks/config to an already-existing browser SDK instance rather than fully initializing `posthog-js` itself.

## State & lifecycle

### State read

- project token and host
- runtime config for persistence, batching, replay, surveys, feature flags, privacy, and debugging
- previously-persisted identity / super properties / opt-out state / cached flags / remote config
- existing singleton or named-instance registry state

### State written

- enabled / initialized state
- stored runtime config
- initialized component references (storage, queues, transport, session manager, integrations)
- restored local identity/consent/cache state
- a replacement anonymous identity, and the removal of the identity-bound state, when the stored distinct id is unusable
- callback registrations and lifecycle subscriptions

### Lifecycle behavior

- Setup is normally called once per process/client instance.
- Repeated setup on an already-enabled singleton usually logs and returns without reinitializing.
- Browser can create separate named instances; most native/mobile SDKs instead require `shutdown()` / `close()` / `Shutdown()` before a fresh reinitialization.
- Setup often begins background work immediately, but not all follow-up work completes before the public call returns.
- Wrapper SDKs can have mixed lifecycle ownership. Flutter stores wrapper config locally, installs Dart-side integrations, and delegates platform setup; Flutter Web primarily attaches to an already-initialized browser client.

## Error handling

- Setup should not crash in normal misconfiguration cases.
- Missing/invalid config may be logged and ignored, or rejected early with an exception, depending on SDK.
- Individual integration-install or preload failures are commonly logged and isolated so the whole SDK can continue in a partially-initialized state.
- Promise-returning setup surfaces resolve after the setup/delegation path completes, not necessarily after all later preload/network work finishes.

## Concurrency & ordering guarantees

- Setup is serialized by singleton locks, setup locks, or constructor-time sequencing in the audited SDKs.
- After setup completes, later API calls observe initialized component state.
- If public APIs are called before setup finishes, behavior is SDK-specific: some log and ignore, while others expose a separate readiness concept (for example React Native's `ready()`).
- Repeated concurrent setup attempts generally collapse to one initialized instance plus warnings/no-ops, except browser named-instance creation which intentionally supports multiple separately-named instances.

## Interactions

- **persistent storage** — created or bound during setup, then used to restore identity, super properties, consent, and caches.
- **retry-queue / event-batcher / http-client** — created or configured during setup so later capture calls can send data.
- **session-manager** — usually started during setup so later events have session context.
- **remote-config / feature flags** — setup may restore cached state and/or trigger initial loads.
- **consent-gating** — restored opt-out state can change whether integrations are installed and whether capture is allowed.
- **debug** — setup commonly applies initial debug/logging settings from config.
- **shutdown** — tears down the state created by setup and, in many SDKs, is the path required before reinitializing.

## Requirements

### Requirement: Canonical setup behavior

The SDK SHALL implement the canonical `setup` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Setup initializes storage transport queue and identity state
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK has not been initialized
- **WHEN** setup is called with token "test-token" and host "https://mock.posthog.test"
- **THEN** the SDK should be initialized
- **AND** persistent storage should be available
- **AND** the event queue should be available
- **AND** get distinct id should return a non-empty value

#### Scenario: Setup restores persisted local state
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** persistent storage contains anonymous id "anon-123"
- **AND** persistent storage contains registered properties:
  | property | value |
  | plan     | pro   |
- **WHEN** setup is called with token "test-token" and host "https://mock.posthog.test"
- **THEN** get anonymous id should return "anon-123"
- **AND** registered property "plan" should equal "pro"

#### Scenario: Repeated setup does not duplicate singleton state
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** setup is called with token "test-token" and host "https://mock.posthog.test"
- **WHEN** setup is called again with token "test-token" and host "https://mock.posthog.test"
- **THEN** exactly one active SDK instance should exist for the default name
- **AND** lifecycle observers should be installed at most once

### Requirement: Setup replaces a stored distinct id it cannot use

When setup restores persisted identity, a stored distinct id that cannot be used as an identifier SHALL be treated as missing: the SDK SHALL generate a new anonymous id, store it as the distinct id, and mark the user anonymous, instead of restoring the stored value. A stored value is usable when it is a non-empty string, or a finite number in an SDK whose storage decodes numbers. Any other stored value — JSON `null`, a boolean, an object, an array, an empty or whitespace-only string, or a non-finite number — SHALL NOT be restored. An SDK SHOULD also refuse a stored string that its own `identify` refuses, because ingestion will not merge such an id and every install that holds one would otherwise share one person; browser refuses `undefined`, `null`, `distinct_id` and `distinctid` in any case, and its cookieless sentinel outside cookieless mode. The SDK SHOULD log a warning that names the unusable value's type and not the value itself, and SHALL NOT warn when no id was stored at all.

The replacement id is a new identity, so before feature flags load the SDK SHALL drop the persisted state bound to whoever owned the unusable id: the identified user id, groups and stored group properties, stored person properties, the person-processing flag, the alias marker, cached feature flags with their payloads, errors and request metadata, and the record of which flag reads were already reported. It SHALL keep consent, the session, initial person info, and the super properties the app registered — unlike `reset`, which also clears them.

A stored device id that is itself usable SHALL be kept, so the device keeps its identity across the repair; a missing or unusable one SHALL be replaced with the generated id. An identified bootstrapped distinct id SHALL win over an unusable stored id, rather than the stored id winning as an already-identified user. Generating the replacement id can run application code (a configured id generator) and a sibling context can publish an identity through shared storage meanwhile, so an SDK whose storage is shared SHALL re-read it immediately before writing and SHALL keep a usable identity that appeared in the meantime.

The repair runs when setup restores identity. An unusable id that application code stores while the SDK is running is out of scope until the next setup.

#### Scenario: An unusable stored distinct id is replaced with an anonymous id (@client)
- **GIVEN** persistent storage holds the distinct id `null`
- **WHEN** the SDK is set up with token "test-token"
- **AND** an event is captured
- **THEN** get distinct id should return a newly generated anonymous id
- **AND** the captured event's `distinct_id` should be that id
- **AND** the user state should be anonymous

#### Scenario: A usable stored device id survives the repair (@client)
- **GIVEN** persistent storage holds the distinct id `false` and the device id "existing-device"
- **WHEN** the SDK is set up with token "test-token"
- **THEN** get distinct id should return a newly generated anonymous id
- **AND** the stored device id should still be "existing-device"

#### Scenario: The previous owner's state does not follow the replacement id (@client)
- **GIVEN** persistent storage holds the distinct id `null`, the identified user id "user-123", a group of type "company" with key "acme", stored person properties, cached feature flags, and a super property "plan" equal to "pro"
- **WHEN** the SDK is set up with token "test-token"
- **THEN** the identified user id, the groups, the stored person properties and the cached feature flags should be cleared
- **AND** the super property "plan" should still equal "pro"
- **AND** no feature flag request should be sent for "user-123"

#### Scenario: An identified bootstrapped id wins over an unusable stored id (@client)
- **GIVEN** persistent storage holds the distinct id `false` and the user state identified
- **WHEN** the SDK is set up with token "test-token" and a bootstrapped identified distinct id "bootstrap-user"
- **THEN** get distinct id should return "bootstrap-user"
- **AND** the user state should be identified

#### Scenario: A usable stored distinct id is restored unchanged (@client)
- **GIVEN** persistent storage holds the distinct id "user-123" and the user state identified
- **WHEN** the SDK is set up with token "test-token"
- **THEN** get distinct id should return "user-123"
- **AND** no replacement warning should be logged

### Requirement: Project token configuration option name

The project credential a client SDK is configured with is a PostHog project token, not an API key. The SDK SHALL name the configuration option carrying it `projectToken`, adapted to platform casing — `ProjectToken`, or `com.posthog.posthog.PROJECT_TOKEN` for a manifest or `Info.plist` auto-init key.

#### Scenario: Setup accepts the project token option
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK has not been initialized
- **WHEN** setup is called with the project token option set to "test-token" and host "https://mock.posthog.test"
- **THEN** the SDK should be initialized
- **WHEN** capture is called with event "Hello"
- **AND** flush is called
- **THEN** the mock server should have received a batch with API key "test-token"

### Requirement: Deprecated project credential alias

An SDK whose public configuration still names the project token option `apiKey` (or `ApiKey`) SHALL add `projectToken` and keep the old name as a deprecated alias in the same release, so the rename does not require a major version. The alias SHALL resolve to the same value and SHALL be marked deprecated in whatever way the platform expresses deprecation, naming `projectToken` as the replacement: a compile-time deprecation where the platform has one, otherwise a logged warning. An SDK MAY additionally log a runtime warning when the alias is used. The alias MAY be removed only in a major version released after the one that added `projectToken`. Where the configuration surface accepts both names at once — an options object, a provider's props, or a manifest or `Info.plist` key — `projectToken` SHALL win.

#### Scenario: Deprecated alias configures the same token (@legacy_token_alias)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK has not been initialized
- **WHEN** setup is called with the deprecated project credential option set to "test-token" and host "https://mock.posthog.test"
- **THEN** the SDK should be initialized
- **WHEN** capture is called with event "Hello"
- **AND** flush is called
- **THEN** the mock server should have received a batch with API key "test-token"

#### Scenario: Project token option wins over the deprecated alias (@both_token_names_capable)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK has not been initialized
- **WHEN** setup is called with the project token option set to "new-token" and the deprecated project credential option set to "old-token"
- **THEN** the SDK should be initialized
- **WHEN** capture is called with event "Hello"
- **AND** flush is called
- **THEN** the mock server should have received a batch with API key "new-token"

### Requirement: Project token rename stops at the public configuration surface

Renaming the option SHALL NOT change anything below the public configuration surface. Wire payload fields (`api_key`, `token`) keep their names and carry the same value, and persisted queue and preference paths are unchanged so data stored before the rename survives the upgrade. Positional first-argument constructors are unaffected, because the parameter name is not part of the call.

#### Scenario: Setup reads a queue persisted before the rename
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** the mock PostHog server is reset
- **GIVEN** persistent storage contains a queued event named "Earlier"
- **WHEN** setup is called with the project token option set to "test-token" and host "https://mock.posthog.test"
- **AND** flush is called
- **THEN** the mock server should have received a batch with API key "test-token"
- **AND** the batch should contain an event named "Earlier"

### Requirement: Project token environment variable name

Where an SDK reads the project token from an environment variable — a server SDK initialized without an explicit token, a framework integration's generated configuration, or an executable the SDK ships — the variable SHALL be named `POSTHOG_PROJECT_TOKEN`, the environment spelling of the `projectToken` option name. An SDK that reads the token only from code is conformant: this requirement names the variable, it does not require reading one.

An SDK that already reads `POSTHOG_API_KEY` SHALL add `POSTHOG_PROJECT_TOKEN` and keep the old variable as a deprecated fallback in the same release, under the rules of "Deprecated project credential alias": the fallback resolves to the same value, is documented as deprecated naming `POSTHOG_PROJECT_TOKEN` as the replacement, and MAY be removed only in a major version released after the one that added the new name. `POSTHOG_PROJECT_TOKEN` SHALL win when both are set. A `POSTHOG_PROJECT_TOKEN` that is unset, empty, or only whitespace SHALL fall back as if it were unset, rather than initializing the SDK with a blank token.

An explicit token passed in code SHALL win over both variables.

#### Scenario: The project token environment variable configures the SDK
- **GIVEN** an SDK that reads the project token from the environment
- **AND** `POSTHOG_PROJECT_TOKEN` is set to "test-token"
- **WHEN** setup is called with no project token in code
- **THEN** the SDK should be initialized with project token "test-token"

#### Scenario: The deprecated variable is read only when the new one is blank
- **GIVEN** an SDK that reads the project token from the environment and still supports `POSTHOG_API_KEY`
- **AND** `POSTHOG_PROJECT_TOKEN` is set to "   "
- **AND** `POSTHOG_API_KEY` is set to "old-token"
- **WHEN** setup is called with no project token in code
- **THEN** the SDK should be initialized with project token "old-token"

#### Scenario: The project token variable wins over the deprecated one
- **GIVEN** an SDK that reads the project token from the environment and still supports `POSTHOG_API_KEY`
- **AND** `POSTHOG_PROJECT_TOKEN` is set to "new-token"
- **AND** `POSTHOG_API_KEY` is set to "old-token"
- **WHEN** setup is called with no project token in code
- **THEN** the SDK should be initialized with project token "new-token"
