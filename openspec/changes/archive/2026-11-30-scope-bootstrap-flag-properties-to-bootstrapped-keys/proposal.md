## Why

"Bootstrapped flag reporting on `$feature_flag_called`" opens with "for a flag that was
bootstrapped", but it never says what a flag that was *not* bootstrapped carries. The
`$used_bootstrap_value` bullet then calls the property "a global 'a remote response has been
received' marker, not per-key provenance", which reads as if it belongs on every
`$feature_flag_called`. Shipped SDKs split on exactly that reading:

- posthog-ios gates the whole block on `getBootstrapCallMetadata(key)`, which returns nil for a
  key with no bootstrapped value (`PostHogRemoteConfig.swift`), so a non-bootstrapped key carries
  none of the three properties.
- posthog-android does the same through `getBootstrapCalledValues(key)`, whose own comment says it
  returns null "preserving the per-key gating of these properties"
  (`PostHogRemoteConfig.kt`, `PostHog.kt`).
- posthog-js (web) always sets all three, with `$feature_flag_bootstrapped_response` and
  `$feature_flag_bootstrapped_payload` as `null` for a key that was not bootstrapped
  (`packages/browser-common/src/feature-flags.ts`).
- `@posthog/core` always sets `$used_bootstrap_value` and adds the other two only when present
  (`packages/core/src/posthog-core.ts`).

posthog-react-native 5.0 moved to the native gating in
[PostHog/posthog-js#5932](https://github.com/PostHog/posthog-js/pull/5932), behind
`usesLegacyFlagValues()` so posthog-js-lite and `@posthog/electron` keep the always-attached form.
That PR flagged the ambiguity as an open spec divergence rather than resolving it. The spec should
say which shape is canonical so the split stops growing.

The marker's *value* is unchanged: it stays the global "a remote response has been received" signal.
Only attachment is scoped.

## What Changes

- **Bootstrapped flag reporting on `$feature_flag_called`**: state that all three bootstrap
  properties are attached only when the read key had a bootstrapped value, keep the global meaning
  of the `$used_bootstrap_value` value itself, and record the posthog-js (web), posthog-js-lite and
  `@posthog/electron` divergence as a known gap.
- One scenario for a key that was never bootstrapped.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `bootstrap`: **Bootstrapped flag reporting on `$feature_flag_called`**.

## Impact

- posthog-ios, posthog-android and posthog-react-native 5.0 (unreleased) conform.
- posthog-js (web), posthog-js-lite and `@posthog/electron` attach `$used_bootstrap_value` to every
  `$feature_flag_called`; web also attaches the other two as `null`. Recorded as a known gap, not
  changed here.
- Not covered here, and left for a human: posthog-ios and posthog-android keep the
  "flags loaded from remote" signal in memory and reset it each launch, while the shared core reads
  it from the persisted `FlagsEndpointWasHit`. The spec only requires that `reset()` clears it. That
  is a separate question from attachment.
