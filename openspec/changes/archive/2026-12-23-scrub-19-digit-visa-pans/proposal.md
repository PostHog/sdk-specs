## Why

Visa issues valid 19-digit PANs (for example public test PAN `4479667352342682672`), and the default mobile replay body payment-card scrubber added in `PostHog/sdk-specs#338` only tests 13-, 14-, 15-, and 16-digit substrings with Visa pattern `4[0-9]{12}(?:[0-9]{3})?`. That leaves 19-digit Visa card numbers unredacted when body capture is enabled without a custom `maskCapturedNetworkRequest` callback.

Source:

- Review thread: [posthog-ios#1229 discussion_r5031664620](https://github.com/PostHog/posthog-ios/pull/1229#discussion_r5031664620).
- Prior spec PR: [sdk-specs#338](https://github.com/PostHog/sdk-specs/pull/338) (`ff331a56ad38ac7904200cf8d4ee986565a2046f`).
- Reference: `posthog-js` `origin/main` `f69c911a4779533700107cd60a9879145b7b0ddf` still has `4[0-9]{12}(?:[0-9]{3})?` and `maxCCLength = 16` in `packages/core/src/utils/sensitive-values.ts:5,12`. Aligning `@posthog/core` is tracked separately alongside the Mastercard 2-series extension from `#338`.

## What Changes

- `session-replay-privacy` ("Mobile replay network masking callback"):
  - Extend payment-card contiguous substring window lengths from `13-, 14-, 15- and 16-digit` to `13-, 14-, 15-, 16-, and 19-digit`.
  - Extend the Visa prefix pattern from `4[0-9]{12}(?:[0-9]{3})?` to `4[0-9]{12}(?:[0-9]{3}){0,2}`.
  - Update the reference note to record the deliberate divergence from `posthog-js` `origin/main` `f69c911a4` (`packages/core/src/utils/sensitive-values.ts:5,12`).
  - Add scenarios for a valid 19-digit Visa PAN (contiguous, space-grouped, and hyphen-grouped) and a 19-digit Visa-prefixed number failing Luhn (`4479667352342682673`, which also has no matching 13-, 14-, 15-, or 16-digit card substring).
- `acceptance/private/session-replay-privacy.feature`: extend the default body scrubber scenario with contiguous, space-grouped, and hyphen-grouped `4479667352342682672` checks and a Luhn-invalid `4479667352342682673` preservation check.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: default body payment-card scrubber window lengths and Visa prefix pattern inside "Mobile replay network masking callback".

## Impact

- Mobile SDKs implementing mobile replay body capture must test 19-digit windows and match `4[0-9]{12}(?:[0-9]{3}){0,2}` in their default body scrubber.
- Per-SDK implementations and `@posthog/core` alignment remain follow-ups in their own repositories.
- No public API or wire-format change.
