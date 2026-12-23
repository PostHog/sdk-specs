## Why

`feature-flag-called-tracker` says a read whose event is silenced by the client-level feature flag
event default leaves the dedupe tracker untouched, but it says nothing about a read made while the
SDK is opted out. Capture drops that event, so an SDK that marks the dedupe key before capturing
loses the flag's exposure for good: the user opts in, reads the same flag with the same value, and
the tracker suppresses the event until the next tracker reset. Those users go missing from flag
usage and experiment exposure.

Sources:

- posthog-ios [#1144](https://github.com/PostHog/posthog-ios/pull/1144) (merged 2026-12-03) returns
  early from `reportFeatureFlagCalled` while opted out, so the read never enters `flagCallReported`
  and the first read after `optIn()` sends `$feature_flag_called`
  (`PostHog/PostHogSDK.swift`). Its `optIn()` docs say a read made while opted out is not sent later.
- posthog-js [#5481](https://github.com/PostHog/posthog-js/pull/5481) (merged 2026-11-03) takes the
  other path: `PostHogFeatureFlags` records each read made while capture is off and replays it
  through `getFeatureFlagResult` at opt-in, so the event is sent once at opt-in and the dedupe key is
  set then. posthog-react-native inherits this.
- posthog-android `main` marks the key before capture: `sendFeatureFlagCalled` adds the value to
  `featureFlagsCalled` and only then calls `capture(...)`
  (`posthog/src/main/java/com/posthog/PostHog.kt`), which drops the event while opted out. This is
  the failure mode above.

## What Changes

- **New requirement** `A read made while opted out stays reportable` in
  `feature-flag-called-tracker`: a read made while opted out emits no `$feature_flag_called` and
  SHALL NOT mark the dedupe tracker, so the exposure is still reportable after `optIn()`. The SDK
  reports it exactly once after opt-in, either on the next read of the same flag and value or by
  replaying the suppressed read at opt-in.
- Two client scenarios: no event while opted out, and exactly one event when the flag is read again
  after opt-in.
- No existing requirement or scenario changes.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `feature-flag-called-tracker`: one added requirement with two scenarios.

## Impact

Not a breaking change for a conforming SDK; it closes a gap the spec never covered.

- **posthog-ios** already conforms (since #1144).
- **posthog-js** and **posthog-react-native** conform through the replay path: the event is sent at
  opt-in rather than on the next read, which the requirement allows.
- **posthog-android** needs a change: skip the `featureFlagsCalled` update when the SDK is opted out,
  as iOS now does. Flutter on Android inherits the gap through the native SDK.
- Other SDKs were not audited for this change. A client SDK that marks its tracker before capture has
  the same gap.

Open question for human review: whether the spec should pick one of the two paths as the winner.
posthog-ios #1144 says a posthog-js change to drop the replay-at-opt-in behavior is planned but not
merged, and the `opt-in` spec already says opt-in restores capture for future calls only and does not
recreate dropped events, which reads against the replay path. This change deliberately records only
the part both SDKs agree on and leaves the choice open.
