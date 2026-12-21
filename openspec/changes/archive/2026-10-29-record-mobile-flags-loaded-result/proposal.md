## Why

`on-feature-flags` names the **error-aware** listeners (browser, iOS, Android 4.0+, Flutter 6.0+ and
React Native 5.0+) and describes their payload in the surface variants, but no requirement states what
that payload must carry. `reload-feature-flags` has a requirement for reload failures, but does not
cover a reload that is skipped before any request is sent.

Source:

- posthog-android 4.0 ([posthog-android#877](https://github.com/PostHog/posthog-android/pull/877)):
  `PostHogFeatureFlagsLoaded` drops disabled flags, and `PostHog.loadFeatureFlagsRequest()` completes
  a reload with a blank distinct id with the last known flags and `errorsLoading = true`.
- posthog-flutter 6.0 ([posthog-flutter#664](https://github.com/PostHog/posthog-flutter/pull/664)):
  `PostHogFeatureFlagsLoaded` keeps only enabled flags, on every platform the plugin supports.
- posthog-ios 4.0 and posthog-react-native 5.0 pass the same shape with disabled flags left out.
- posthog-js browser: `_prepareFeatureFlagsForCallbacks()` filters disabled flags out of both the keys
  and the variants. `onFeatureFlags()` replays to a late listener without the `errorsLoading` context.

## What Changes

- `on-feature-flags`: add a requirement stating what an error-aware listener's result must carry, that
  disabled flags are left out, and that the result describes the latest load on every invocation path.
  Record the browser replay as a known gap.
- `reload-feature-flags`: widen "Reload completion failure reporting" to a reload skipped because there
  is no usable distinct id, and name every SDK that uses the `PostHogFeatureFlagsLoaded` shape.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `on-feature-flags`: the error-aware listener result is stated as a requirement.
- `reload-feature-flags`: a reload skipped for lack of a distinct id is reported as a failure.

## Impact

- **posthog-android 4.0**, **posthog-ios 4.0** and **posthog-react-native 5.0** need no change.
- **posthog-js browser** should pass the latest load's `errorsLoading` when it replays flags to a late
  listener. **posthog-flutter** on web inherits that gap.
- **js-core** is unaffected: its callback has no error indication. Unity stays readiness-only.
