## Why

"Bootstrapped and overridden values emit no exposure" says that the next read after a flags response applies the trigger. An application that reads the flag once, before the response, never makes that next read. It showed the user a variant, but no `$experiment_exposure` is ever sent, and the experiment misses that user. For a config version 1 flag the same read counts, because ingestion derives the exposure from its `$feature_flag_called`.

This happens when the application reads a flag at startup, or in a component that is gone before the response. An application that reads the flag again on every response, as the posthog-js React hooks do while they are mounted, already sends the exposure.

## What Changes

- **Bootstrapped and overridden values emit no exposure.** A flags response also confirms an earlier tracked read that returned a bootstrapped value, when the response has a config version 2 record with the same value and payload for the same distinct ID and groups. The SDK then emits the attributed `$feature_flag_called` and the `$experiment_exposure` without another read, through the usual dedupe.
  - The requirement says when the SDK drops the earlier read (another value, another distinct ID, `reset`) and when it keeps waiting (a failed request, or a response without a record for the flag).
  - A bootstrapped value still emits no exposure by itself, and an override still suppresses it.
  - Five new scenarios. The existing scenarios are unchanged.
- **Acceptance features.** `experiment-exposure.feature` gets the same five scenarios.

## Reference mapping

The reference implementation is posthog-js: [PostHog/posthog-js#6342](https://github.com/PostHog/posthog-js/pull/6342) (open, not merged). Tests: `packages/browser-common/tests/flag-events.spec.ts` ("a read of a bootstrapped value") and `packages/browser/src/__tests__/featureflags-exposure.test.ts` ("a bootstrapped flag that is read once, before a response has its record").

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `experiment-exposure`: "Bootstrapped and overridden values emit no exposure".

## Impact

- posthog-js (web) conforms with the pull request above. It does not request flags on page load when flags are bootstrapped, so the confirmation comes with the first later load: `reloadFeatureFlags()`, a changed person property, or the periodic refresh.
- `@posthog/browser`, posthog-react-native, posthog-ios, posthog-android and posthog-flutter do not send `$experiment_exposure` yet. They need this rule when they add the event.
- Config version 1 flags do not change.
- An application that never requests flags after the read still gets no exposure from it. That needs the records themselves in `bootstrap`, which is a public API change and is not part of this one.
