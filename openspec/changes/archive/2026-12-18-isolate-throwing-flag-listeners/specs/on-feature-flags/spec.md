## ADDED Requirements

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
