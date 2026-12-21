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
   - Unity primarily exposes a readiness signal with no direct payload; callers re-read flags through getter APIs when notified.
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
- Wrapper SDKs may translate platform-native notifications into their own callback surface. Flutter maps native/browser flag-loaded signals into the listeners registered with `Posthog().onFeatureFlags(...)`.

## Error handling

- Registering the callback should not throw in normal operation.
- A callback that throws is caught and logged, and neither the other callbacks nor the operation that notified them is affected. See **A listener that throws reaches no other listener and no caller**.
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

### Requirement: A listener that throws reaches no other listener and no caller

When the SDK notifies feature-flag listeners and one of them throws, the SDK SHALL catch the
throwable, record it through the SDK's own logging, and carry on. Isolation is **per registered
listener**: every other listener SHALL still be invoked with the same notification, whether it was
registered before or after the one that threw, and whether it is the application's listener or one
the SDK registered for its own integrations (surveys, replay, experiment exposure).

The throwable SHALL NOT propagate to the caller of the operation that triggered the notification.
That operation — a flag load or reload, a capture call, `setup()`, or an identity change that
reloads flags — SHALL continue to completion as if the listener had returned normally, including
the work it does after notifying: committing flag state, releasing an in-flight load, scheduling a
flush, and starting a flush timer.

The SDK SHALL NOT unsubscribe a listener, or otherwise stop delivering to it, because it threw. The
next notification SHALL reach it like any other.

A throwing logger SHALL NOT escape either; the SDK SHALL leave its own state consistent whatever
the listener and the logger do.

This requirement applies to SDKs whose host language delivers an error the SDK can catch
(JavaScript, Kotlin/Java, Python, Dart, C#, Ruby, PHP). A Swift trap (`fatalError`, a failed
`precondition`, a forced unwrap of `nil`) is not catchable and is out of scope; so is a Go panic the
SDK does not already recover.

Reference: posthog-js `origin/main` `e9c076b9ef2813a23b8d1229091d466d7a60a3b6`
(`packages/core/src/eventemitter.ts:5-10` wraps each listener in `callListener`, applied per
listener in `emit` at `:32-39`; `packages/browser-common/src/utils/simple-event-emitter.ts:4-9`
and `:26-32` do the same for the browser bundle). posthog-android `origin/main`
`05bbea80414f798d19b11f0b5599433b3d4fa20f`
(`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:296-305` is `runSafely`,
applied per listener at `:286` and `:293` and around each callback at `:317-322`; its nested catch
at `:300-303` is the throwing-logger rule). posthog-js reached this behavior in
[PostHog/posthog-js#6143](https://github.com/PostHog/posthog-js/pull/6143) for the browser bundle
and [PostHog/posthog-js#6253](https://github.com/PostHog/posthog-js/pull/6253) for `@posthog/core`,
which `posthog-node` and `posthog-react-native` build on.

#### Scenario: A throwing listener does not stop the other listeners (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered that throws when invoked
- **AND** a second feature flag listener is registered
- **WHEN** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
- **THEN** the second feature flag listener should be invoked with flags:
  | key     | value |
  | beta-ui | true  |

#### Scenario: A throwing listener does not fail the operation that notified it (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered that throws when invoked
- **WHEN** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
- **THEN** the call that loaded the flags should not throw
- **AND** reading feature flag "beta-ui" should return true

#### Scenario: A listener that threw still receives the next notification (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** a feature flag listener is registered that throws when invoked
- **WHEN** feature flags are loaded with values:
  | key     | value |
  | beta-ui | true  |
- **AND** feature flags are loaded with values:
  | key     | value |
  | beta-ui | false |
- **THEN** the feature flag listener that throws should have been invoked twice
