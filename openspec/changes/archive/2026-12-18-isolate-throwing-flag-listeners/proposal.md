## Why

`on-feature-flags` says only, in prose under **Error handling**, that "Some SDKs catch and log
callback exceptions so one failing handler does not break flag loading." Nothing requires it, so an
SDK that lets a listener's exception escape is not out of contract today.

Two posthog-js fixes closed that hole from the same cause, a month apart:

- [PostHog/posthog-js#6143](https://github.com/PostHog/posthog-js/pull/6143) for
  `@posthog/browser-common`.
- [PostHog/posthog-js#6253](https://github.com/PostHog/posthog-js/pull/6253) for `@posthog/core`,
  merged 2026-12-17. Before it, `SimpleEventEmitter.emit` called each listener directly: a throwing
  listener skipped every later listener, including the wildcard ones, and the exception propagated
  out of `PostHogCoreStateless.enqueue` (and `PostHog.enqueue` in `posthog-node`) before the
  background flush and the flush timer were scheduled. So one application listener could stop events
  being sent at all.

posthog-android already isolates each callback with `runSafely`. The two SDKs now agree, and the
behavior is observable to an application, so it belongs in the spec rather than in prose that says
"some SDKs".

## What Changes

- **`on-feature-flags`, new requirement "A listener that throws reaches no other listener and no
  caller".**
  - The SDK catches the throwable, logs it, and invokes every other registered listener with the
    same notification. Isolation is per registered listener, not per notification.
  - The throwable does not propagate to the caller of the operation that notified — a load or
    reload, a capture call, `setup()`, or an identity change — and that operation finishes the work
    it does after notifying (committing flag state, releasing the in-flight load, scheduling the
    flush and its timer).
  - A listener is not unsubscribed because it threw; the next notification still reaches it.
  - A throwing logger does not escape either.
  - Applies to SDKs whose host language delivers a catchable error. A Swift trap and an
    unrecovered Go panic are out of scope.
  - Three scenarios: the other listeners still run, the operation still completes and getters read
    the new values, and the throwing listener is notified again.
- **`on-feature-flags`, Error handling prose.** "Some SDKs catch and log callback exceptions"
  becomes a pointer to the requirement, so the descriptive text no longer reads as optional.

Not in this change: the same isolation for other listener surfaces the same emitter serves
(`on('error')`, survey and replay subscribers). The two posthog-js fixes cover them through the
shared emitter, but no other SDK's behavior there was read, so the winner isn't established.

## Reference mapping

- posthog-js `origin/main` `e9c076b9ef2813a23b8d1229091d466d7a60a3b6`:
  `packages/core/src/eventemitter.ts:5-10` (`callListener` catches and logs through
  `logger.critical`), applied per listener in `emit` at `:32-39`;
  `packages/browser-common/src/utils/simple-event-emitter.ts:4-9` and `:26-32` are the same shape.
  Tests: `packages/core/src/__tests__/eventemitter.spec.ts` (throwing named and wildcard listeners).
- posthog-android `origin/main` `05bbea80414f798d19b11f0b5599433b3d4fa20f`:
  `posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:296-305` (`runSafely`), applied
  per listener at `:286` and `:293`, around the callbacks at `:317-322`, and with the nested
  logger catch at `:300-303`.
- posthog-ios `PostHog/PostHogRemoteConfig.swift` notifies listeners with Swift closures, which
  carry no catchable error; the requirement scopes it out rather than asking for an impossible
  catch.

Behavior for posthog-python, posthog-ruby, posthog-php, posthog-go, posthog-dotnet, posthog-java,
posthog-flutter and posthog-kmp was **not** read for this change. The requirement states the winner
the two reference SDKs agree on; per-SDK conformance is a follow-up for the compliance matrix.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `on-feature-flags`: new requirement "A listener that throws reaches no other listener and no
  caller", plus the Error handling prose that now points at it.

## Impact

- posthog-js (browser, `@posthog/core`, `posthog-node`, `posthog-react-native`): conforms once
  [#6253](https://github.com/PostHog/posthog-js/pull/6253) ships; released versions before it do
  not.
- posthog-android: already conforms.
- posthog-ios: out of scope for the language reason above.
- Every other SDK: unverified. Per-SDK scores are not changed in this change.
- Applications gain a guarantee that a bug in their own flag listener cannot stop other listeners,
  or stop the SDK sending events.
