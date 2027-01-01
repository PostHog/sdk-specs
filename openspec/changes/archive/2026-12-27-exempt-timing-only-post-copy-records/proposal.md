## Why

`session-replay-privacy` ("Mobile replay network masking callback") bounds the mobile pending
post-copy queue at an unqualified `32` records. Both shipped implementations of that queue bound
only payload records at `32` and give timing-only records a separate `1,024`-record ceiling, so a
default-configuration app (network timing on, headers and bodies off, no callback) does not lose
timing records to a burst under replay executor backpressure.

Source:

- [posthog-ios#1229](https://github.com/PostHog/posthog-ios/pull/1229) (merged 2026-12-24,
  `7d3351d85d56d318bb3d7cc63b13b2d0904a9e04`): `PostHog/Replay/PostHogReplayNetworkLifecycle.swift:123-125`
  declares `maxPendingRecords = 32`, `maxPendingTimingRecords = 1024`, `maxPendingBodyBytes = 16_000_000`,
  and `:580` classifies a record with `hasHeaders || hasBody || config.maskCapturedNetworkRequest != nil`.
  Its PR description lists the exemption as a deliberate divergence from
  [sdk-specs#338](https://github.com/PostHog/sdk-specs/pull/338).
- [posthog-android#1109](https://github.com/PostHog/posthog-android/pull/1109) (merged 2026-12-24,
  `d35f17b4f70862c530cdb8460308c17788267c9e`): the same three constants in
  `posthog/src/main/java/com/posthog/internal/replay/PostHogReplayNetworkCaptureProcessor.kt:13-15`,
  the same classification in `posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:502-505`,
  and a note in the PR description that the unqualified spec cap is "tracked for spec alignment".

The same PRs also moved `posthog-android` to a serial background processor, which retires the
in-spec note that `posthog-android` at `0175fcc83` still built the timing record synchronously
inside `read()` and `close()`.

## What Changes

- `session-replay-privacy` ("Mobile replay network masking callback"):
  - Qualify the `32`-record pending post-copy cap as a payload-record cap, and define a payload
    record as one carrying recorded headers, a copied body, or a configured
    `maskCapturedNetworkRequest` callback.
  - Add the separate `1,024`-record ceiling for timing-only records, with the `16,000,000`-byte
    bound shared across both kinds.
  - Replace the stale `posthog-android` `0175fcc83` synchronous-timing-record note with references
    to the shipped `posthog-ios` and `posthog-android` bounds.
  - Add a scenario for a `33`-request timing-only burst surviving the payload cap.
- `session-replay-privacy` overview ("Concurrency & ordering guarantees"): mirror the split bounds.
- `acceptance/private/session-replay-privacy.feature`: add the matching timing-only burst scenario.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: pending post-copy queue record bounds inside "Mobile replay network
  masking callback".

## Impact

- Mobile SDKs implementing mobile replay network capture must not drop timing-only records at the
  `32`-record payload cap, and must bound them at `1,024` pending records instead.
- `posthog-ios` and `posthog-android` already match; `posthog-flutter`, `posthog-react-native` and
  `posthog-kmp` inherit the bounds through the native layers they wrap.
- No public API or wire-format change.
