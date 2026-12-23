## Narrative alignment

When syncing this delta into `openspec/specs/session-replay-network-timing/spec.md`:

- Update the `posthog-react-native` signature comment from `iOS only` to `Android and iOS`, noting `@posthog/react-native-plugin` `3.2.0+`, automatic `NetworkingModule` capture, and `PosthogReactNativePlugin.networkInterceptor()` for `expo/fetch` and custom OkHttp clients.
- Scope the pre-combined local/remote setup divergence to `posthog-react-native` on iOS, and note that Android forwards only the local `captureNetworkTelemetry` option to native (`packages/react-native/src/posthog-rn.ts:4889`).
- Document the narrow Android `PostHogNetworkForwardingInterceptor` start-time local flag selection divergence (`PostHogNetworkForwardingInterceptor.kt:15-27`) and the upstream `posthog-android` `4.4.2` explicit-stop gap (`PostHog/posthog-android#1105`).
- Widen the `shutdown()` / `close()` known divergence to cover both iOS and Android (`packages/react-native/src/posthog-rn.ts:1201-1257`) and link `PostHog/posthog-js#6350`.

No requirement or scenario changes.
