# On Feature Flags Specification

## Purpose

`on-feature-flags` registers a callback/listener that is invoked when **feature flags become available or are updated**.

It is the public notification surface for "flags are ready, reload your UI / re-read flag values now" behavior.

This API does **not** itself fetch flags or evaluate them; it subscribes to the results of the SDK's existing feature-flag loading flow.

## Applicability

`client` — this is a client-side callback/event surface tied to ambient feature-flag state.

## Public signatures

### Canonical client signature

```ts
onFeatureFlags(
  callback: (context?: {
    flags?: string[]
    variants?: Record<string, string | boolean>
    errorsLoading?: boolean
  }) => void
): Unsubscribe | void
```

The exact callback shape varies by SDK:

- some pass the loaded flag keys and/or variants directly
- some expose only a no-argument "flags are ready" signal and require callers to read values via getter APIs
- some return an unsubscribe function, while others use config-time callback fields or event subscription syntax instead

### Surface variants

- **browser:** `onFeatureFlags(callback): () => void`
- **js-core:** `onFeatureFlags(callback): () => void` with a simpler callback that receives the latest `featureFlags` map/list
- **react-native:** `onFeatureFlags(callback): () => void` whose callback receives `{ flags, variants, errorsLoading }`: the enabled flag keys, their variants, and whether the latest load failed (5.0+; 4.x passes the latest `featureFlags` map, like js-core)
- **iOS:** `onFeatureFlags(callback) -> Subscription` with `unsubscribe()`, whose callback receives the enabled flag keys, their variants, and `errorsLoading`; also available from Objective-C as `onFeatureFlags:`
- **Android:** `onFeatureFlags(PostHogFeatureFlagsCallback): PostHogFeatureFlagsSubscription` on the
  instance and on the static `PostHog` facade (4.0+), whose callback receives a
  `PostHogFeatureFlagsLoaded` with the enabled flag keys, their variants, and `errorsLoading`, whose
  handle exposes `unsubscribe()`, and which can be called before `setup()`;
  `reloadFeatureFlags(onFeatureFlags?)` remains as a one-off completion. 4.0 removes `PostHogConfig.onFeatureFlags`.
- **Flutter:** `Posthog().onFeatureFlags(callback): PostHogFeatureFlagsSubscription` (6.0+), which can be called before `setup(...)` and whose callback receives the enabled flag keys, their variants, and `errorsLoading`. 6.0 removes `PostHogConfig.onFeatureFlags`.
- **Unity:** `PostHogConfig.OnFeatureFlagsLoaded = Action` and static event `PostHog.OnFeatureFlagsLoaded += handler`

`on-feature-flags` is used as the canonical name because the majority of audited client surfaces use that phrase directly.

## Behavior

1. **Register a callback/listener with the SDK's feature-flag subsystem.**
   - Method-style APIs return an unsubscribe function.
   - Config/event-style APIs store the callback or attach/remove a handler through event syntax.
2. **Invoke the callback when flags become ready.**
   - This can happen after startup preload, cache hydration, remote reload, identity change, or any other flag refresh path.
3. **Invoke again on subsequent updates.**
   - The callback is not one-shot; it is intended to react to future flag changes as well.
4. **Pass callback data according to SDK style.**
   - Browser, iOS, Android 4.0+, Flutter 6.0+, and React Native 5.0+ pass enabled flag keys, variants,
     and an error indication like `errorsLoading`.
     These are the **error-aware** listeners.
   - js-core (and React Native 4.x) expose a simpler callback shape centered on the latest feature-flag values,
     with no error indication.
   - Browser, iOS, Android 4.0+, Flutter 6.0+, React Native, and js-core are the **payload-carrying** listeners.
   - Unity primarily exposes a readiness signal with no direct payload; callers re-read flags through getter APIs when notified. Android before 4.0 and Flutter before 6.0 were readiness-only too.
5. **Support immediate invocation when state is already loaded in some SDKs.**
   - Browser, iOS, Android 4.0+, Flutter 6.0+, and React Native 5.0+ call the callback once with the
     current values if flags were already loaded. Android's reload completion is not part of this group.
   - Other SDKs may instead invoke only on the next load/update cycle.
6. **Do not mutate flags by subscribing.** The callback only observes flag readiness/change notifications.
7. **Handle missing/no-flag cases SDK-specifically.**
   - Some implementations still invoke the callback even when there are no flags or when loading errored, so app code waiting on readiness can continue.
   - Quota-limited flag responses are not covered by the failed-load scenario below; SDK behavior remains implementation-specific until the cross-SDK contract is settled.

## State & lifecycle

### State read

- current loaded/cached feature-flag state
- registered callback/listener list
- feature-flag loading lifecycle state (`loaded`, updating, errored)

### State written

- callback/listener registrations
- unsubscribe/remove-handler bookkeeping in SDKs that support it

### Lifecycle behavior

- Callbacks can be registered during setup or later at runtime.
- They remain active until explicitly unsubscribed/removed, or until the SDK instance is torn down.
- Startup flag preload paths may trigger the callback early in app lifecycle.
- Cache-driven startups can also trigger the callback before a fresh network reload completes.
- Wrapper SDKs may translate platform-native notifications into their own callback surface. Flutter maps native/browser flag-loaded signals into the listeners registered with `Posthog().onFeatureFlags(...)`, carrying the platform result's values and error state into the Dart result rather than dropping them.

## Error handling

- Registering the callback should not throw in normal operation.
- Some SDKs catch and log callback exceptions so one failing handler does not break flag loading.
- Uninitialized or missing flag subsystems may call back with an error context or simply return a no-op unsubscribe, depending on SDK.

## Concurrency & ordering guarantees

- Callbacks are invoked after the corresponding flag update/load work has committed enough state for getters to read the new values. On SDKs with a main/UI thread, delivery happens on that thread; posthog-ios delivers on the main thread after its getters already return the new values. posthog-android 4.0 makes the same split: `onFeatureFlags(...)` listeners run on the main thread after its getters already return the new values, while the `reloadFeatureFlags` completion stays on the SDK's background thread.
- Ordering between multiple callbacks follows the SDK's own listener/event registration model.
- If flags update rapidly, callbacks may fire multiple times; callers should treat them as change notifications, not exactly-once events.

## Interactions

- **`reload-feature-flags`** — commonly triggers this callback when the refresh completes.
- **feature-flag getter APIs** (`get-feature-flag`, `is-feature-enabled`, etc.) — callers often re-read them inside the callback.
- **setup / remote-config / preload paths** — initial flag loading may invoke the callback automatically.
- **identity-changing APIs** such as `identify(...)` / `group(...)` — in some SDKs these can trigger flag reloads, which then trigger the callback.

## Requirements

### Requirement: Canonical on-feature-flags behavior

The SDK SHALL implement the canonical `on-feature-flags` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Listener is invoked when feature flags are loaded
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
- **THEN** the feature flag listener should be invoked with flags:
  | key     | value |
  | beta-ui | true  |

#### Scenario: Listener registered after flags are ready is invoked with current values
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** feature flags are already loaded with values:
  | key     | value |
  | beta-ui | true  |
- **WHEN** a feature flag listener is registered
- **THEN** the feature flag listener should be invoked with flags:
  | key     | value |
  | beta-ui | true  |

#### Scenario: Listener can be unsubscribed
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** the feature flag listener is unsubscribed
- **AND** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
- **THEN** the feature flag listener should not be invoked again

#### Scenario: Listener is invoked with the last known flags when a non-quota load fails
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** feature flags are already loaded with values:
  | key     | value |
  | beta-ui | true  |
- **AND** a feature flag listener is registered
- **WHEN** a feature flag load fails for a reason other than quota limiting
- **THEN** the feature flag listener should be invoked
- **AND** payload-carrying feature flag listeners should receive flags:
  | key     | value |
  | beta-ui | true  |
- **AND** error-aware feature flag listeners should be told that loading flags errored

### Requirement: Lifetime of a runtime listener registration

A runtime listener registration — a method that registers a callback and returns an unsubscribe handle or function, as posthog-js, posthog-ios 4.0, posthog-android 4.0 and posthog_flutter 6.0 do — SHALL stay active until the caller unsubscribes it, including across a `close()`/`setup()` cycle. Unsubscribing SHALL stop delivery for that registration only, and SHALL be safe to call more than once. A config-time callback field has no handle to outlive anything and is out of scope.

#### Scenario: A registration keeps receiving loads after a teardown and re-setup
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** the SDK is closed
- **AND** the SDK is initialized with token "test-token"
- **AND** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
- **THEN** the feature flag listener should be invoked with flags:
  | key     | value |
  | beta-ui | true  |

### Requirement: Loads discarded by reset or close reach no listener

A flag load already in flight when `reset()` or `close()` ran SHALL NOT be delivered to a listener when it completes, and SHALL NOT be replayed to a listener registered afterwards: it carries the flags of the identity or instance the caller just discarded. The SDK MAY drop such a load by any means it chooses.

#### Scenario: A load in flight across reset is not delivered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** a feature flag load starts
- **AND** the SDK is reset before that load completes
- **AND** that load completes with values:
  | key     | value |
  | beta-ui | true  |
- **THEN** the feature flag listener should not be invoked

#### Scenario: A load dropped by reset is not replayed to a later listener
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **WHEN** a feature flag load starts
- **AND** the SDK is reset before that load completes
- **AND** that load completes with values:
  | key     | value |
  | beta-ui | true  |
- **AND** a feature flag listener is registered
- **THEN** the feature flag listener should not be invoked

### Requirement: Empty variant is left out of the flags a listener receives

A payload-carrying listener SHALL treat a flag whose value is the empty string `""` as disabled and leave it out of the flag keys and variants it receives, like a flag whose value is `false`. Readiness-only listeners are not affected.

posthog-react-native 5.0 leaves it out. Known gap: posthog-js core (and posthog-react-native 4.x) pass the raw flag map, which still contains the `""` entry. A follow-up should drop it there.

#### Scenario: Listener does not receive an empty variant flag
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** feature flags are loaded with values:
  | key       | value |
  | beta-ui   | true  |
  | legacy-ui | ""    |
- **THEN** the feature flag listener should be invoked
- **AND** payload-carrying feature flag listeners should receive flags:
  | key     | value |
  | beta-ui | true  |
- **AND** payload-carrying feature flag listeners should not receive flag "legacy-ui"

### Requirement: Flags-loaded result on an error-aware listener

An error-aware flag-loaded listener SHALL receive, in the SDK's documented representation, all three
of: the keys of the enabled flags, the value of each enabled flag (`true` or its variant string), and
whether the latest load failed. The representation MAY be one result object (posthog-ios 4.0,
posthog-android 4.0, posthog-flutter 6.0 and posthog-react-native 5.0 each pass a
`PostHogFeatureFlagsLoaded` with `flags`, `variants` and `errorsLoading`) or separate arguments
(posthog-js browser passes the flag keys, the variants, and a context carrying `errorsLoading`). This
spec does not require one argument list across platforms. The simpler js-core callback, which has no
error indication, is outside this requirement.

A disabled flag SHALL be omitted from both the keys and the variants rather than carried with a
`false` value, so an empty result and "every flag is off" are the same observation. An SDK SHALL NOT
report a disabled flag as enabled to make the two distinguishable; a caller that needs the full map
reads it through the getter APIs.

The result SHALL describe the latest load on every invocation path, not only after a successful
remote load. A path that serves cached, bootstrapped or last-known values, including the replay to a
late-registered listener, SHALL carry those values, and when the latest load failed it SHALL report
the failure rather than present the retained values as freshly loaded. An SDK SHALL NOT substitute an
empty or synthesized success for a result it cannot determine. Classification of quota-limited and
partial-computation responses is SDK-specific.

Known gap: when posthog-js browser replays the current flags to a late-registered listener, it passes
no context, so a failed latest load is not reported there. posthog-flutter on web reads the missing
context as `errorsLoading: false`.

#### Scenario: Listener result carries the enabled flags and their variants
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** feature flags are loaded with values:
  | key        | value   |
  | beta-ui    | true    |
  | new-layout | variant |
- **THEN** payload-carrying feature flag listeners should receive flags:
  | key        | value   |
  | beta-ui    | true    |
  | new-layout | variant |
- **AND** error-aware feature flag listeners should not be told that loading flags errored

#### Scenario: A disabled flag is left out of the listener result
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered
- **WHEN** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
  | old-ui  | false |
- **THEN** error-aware feature flag listeners should receive flags:
  | key     | value |
  | beta-ui | true  |
- **AND** error-aware feature flag listeners should not receive flag "old-ui"
