## Why

`session-replay-network-timing` currently lists `posthog-react-native`'s `captureNetworkTelemetry` option as iOS only and describes its remote-gating divergence without distinguishing Android. PostHog/posthog-js#6313 adds Android session replay network timing capture via `@posthog/react-native-plugin` (`3.2.0+`) and `posthog-android` (`4.4.2+`), hooking React Native's `NetworkingModule.customClientBuilder` automatically and exposing `PosthogReactNativePlugin.networkInterceptor()` for `expo/fetch` and custom OkHttp clients.

Source:

- Implementation PR: [PostHog/posthog-js#6313](https://github.com/PostHog/posthog-js/pull/6313) (`4afbf591b`):
  - `packages/react-native/src/posthog-rn.ts:4889` (Android forwards only the local `captureNetworkTelemetry` option, letting `posthog-android` evaluate the live remote `capturePerformance` gate)
  - `packages/react-native-plugin/android/src/main/java/com/posthogreactnativeplugin/PostHogNetworkInstall.kt:53-79` (`NetworkingModule.customClientBuilder` automatic hook)
  - `packages/react-native-plugin/android/src/main/java/com/posthogreactnativeplugin/PostHogNetworkForwardingInterceptor.kt:15-27` (selects `PostHogOkHttpInterceptor(true|false)` delegate at request start)
  - `packages/react-native-plugin/android/src/main/java/com/posthogreactnativeplugin/PosthogReactNativePlugin.kt:69` (`PosthogReactNativePlugin.networkInterceptor()`)
- Related follow-ups: [PostHog/posthog-android#1105](https://github.com/PostHog/posthog-android/issues/1105), [PostHog/posthog-js#6350](https://github.com/PostHog/posthog-js/issues/6350).

## What Changes

- `session-replay-network-timing`: updates the `posthog-react-native` public signature snippet to cover Android and iOS (noting `@posthog/react-native-plugin` `3.2.0+`, automatic `NetworkingModule` capture, and `PosthogReactNativePlugin.networkInterceptor()`), scopes the pre-combined remote-config divergence to iOS, documents Android's live remote gating and start-time local flag selection plus upstream PostHog/posthog-android#1105, and updates the `shutdown()` divergence note to cover both iOS and Android linking PostHog/posthog-js#6350.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-network-timing`: `posthog-react-native` platform coverage and known-divergence narrative.

## Impact

Not a breaking change. No normative requirement or scenario text changes.

- **posthog-react-native**: Android coverage and known divergences now match PostHog/posthog-js#6313 (`4afbf591b`).
- Other SDKs: unaffected.
