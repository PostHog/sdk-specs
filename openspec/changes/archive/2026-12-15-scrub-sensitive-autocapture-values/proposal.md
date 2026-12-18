## Why

Autocapture puts values read from the application's own UI on the event: the element's visible
text, selected attributes or component props, the app's capture attributes, copied content and a
link URL. Those values can hold a card number or a social security number without the app ever
marking the element, for example a saved-card row that reads "4111 1111 1111 1111" or an SSN in an
`accessibilityLabel`.

The spec covers this in one clause of Behavior step 2: "Ignore sensitive controls and values such as
password fields or values that look unsafe to collect where the platform implementation can detect
them." It names no rule, so a value that one SDK drops another sends. That is what happened: the
browser has dropped such values since its first autocapture, React Native sent them until
[PostHog/posthog-js#6177](https://github.com/PostHog/posthog-js/pull/6177).

That change ported the browser's checks into React Native and moved the shared parts into
`@posthog/core` (`packages/core/src/utils/sensitive-values.ts`), so one rule now decides for both.
The rule is observable on the wire, which makes it contractual, and the spec should state it instead
of leaving each SDK to invent one.

## What Changes

- **autocapture.** New requirement "Autocapture value sensitivity filtering":
  - It applies to SDKs whose autocapture puts values read from the UI on the event. Values the SDK
    generates itself (tag names, hierarchy positions, coordinates, `$event_type`) are out of scope,
    as is the SDK's own label prop or attribute, which names the element and becomes its tag name.
  - A value longer than 100,000 characters is dropped unscanned, so one large attribute cannot slow
    an interaction.
  - A card number is a digit string matching the issuer prefixes of the common brands that also
    passes the Luhn checksum, matched over whole digit groups separated by whitespace or dashes (at
    most five groups, at most 16 digits), and a match covered by a UUID is not one.
  - A social security number is a whole value of nine digits with optional dashes
    (`\d{3}-?\d{2}-?\d{4}`). A nine-digit order id is dropped too; this is accepted, and matches
    the shipped browser behavior.
  - Visible text keeps everything but the card numbers in it, and loses a whitespace-separated token
    that is itself a card number or an SSN. Text with nothing to remove is sent unchanged, spacing
    included.
  - An attribute, prop or capture-attribute value that matches is not captured at all.
  - The element itself is still captured, so the interaction is not lost.
  - Where a captured value can be URL-encoded (browser attributes and `href`), the SDK also checks
    the decoded forms, and treats a value still encoded when decoding stops as a card number.
  - Filtering is mandatory: there is no config option to send the unfiltered value.
- **Behavior step 2** of the same spec points its "values that look unsafe to collect" clause at the
  new requirement instead of leaving the rule to the platform.

- **Acceptance.** `acceptance/private/autocapture.feature` gains the same six scenarios, next to the
  existing "Sensitive input values are not captured" scenario. Their steps are bound by no adapter
  yet, and the feature is not opted into the integration suite, so nothing runs them today.

The change is applied and archived in this PR.

## Reference mapping

posthog-js `origin/main` `474856df4de77f36438444a9d5ba9c1b56753c4e`:

- `packages/core/src/utils/sensitive-values.ts:4-105` is the shared rule: the brand patterns
  (`coreCCPattern`), `passesLuhnCheck`, `maxCCLength` 16, five digit groups, the UUID guard
  (`isInsideUuid`), `removeCreditCardNumbers`, `containsAnyCreditCardNumber`, `anchoredSSNRegex`
  (`\d{3}-?\d{2}-?\d{4}`) and `maxCheckedElementValueLength` 100,000.
- `packages/browser-common/src/utils/autocapture-utils.ts:987-1012` (`shouldCaptureValue`) gates
  attribute and class capture, `:62-88` (`makeSafeText` / `makeEdgeSpacedSafeText`) cuts card numbers
  out of text and drops unsafe tokens, `:942-953` (`containsEncodedCreditCardNumber`) handles
  URL-encoded values. Call sites: `packages/browser-common/src/autocapture.ts:102` (capture
  attributes), `:153` (class), `:167` (attributes), `:274` (`href`), `:803` (copied content).
- `packages/react-native/src/autocapture.tsx:74-89` (`isSafeValue`, `makeSafeText`) and `:252-263`
  apply the same rule to `children` text, `propsToCapture` and
  `data-ph-capture-attribute-*`, with the label prop exempt. The URL-decoding check is deliberately
  left out there, because React Native props are not URLs.

Covering tests: `packages/react-native/test/autocapture.spec.ts` (card numbers and SSNs as whole
values, a card number inside longer text, a UUID kept, Luhn failures kept, the length limit, the
label exemption) and the browser's existing `autocapture-utils` tests. Merged in
[PostHog/posthog-js#6177](https://github.com/PostHog/posthog-js/pull/6177); the grouped-text removal
it builds on is [PostHog/posthog-js#6094](https://github.com/PostHog/posthog-js/pull/6094).

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `autocapture`: adds "Autocapture value sensitivity filtering" and points Behavior step 2 at it.

## Impact

- posthog-js browser and `@posthog/browser`: already conform; the requirement records what they do.
- posthog-react-native: conforms from the release that carries
  [PostHog/posthog-js#6177](https://github.com/PostHog/posthog-js/pull/6177). React Native Web
  clicks go through the same React Native path.
- posthog-ios: does **not** conform. Its autocapture filters sensitive *controls*
  (`PostHog/Autocapture/PostHogAutocaptureEventTracker.swift:545-550` skips a `UITextField` or
  `UITextView` whose traits are sensitive) but never inspects the value it captures:
  `:562-575` (`sanitizeText`) only trims and normalizes whitespace, under the comment "TODO: Filter
  out or obfuscate strings that look like sensitive data" at `:560`. A label or button title holding
  a card number is sent today. posthog-ios `origin/main`
  `bbdafdaadeb9374c0d8ffe704362eaf1e93e0c59`. This is a real gap for the iOS team, not a blocker for
  the spec.
- posthog-android has no generic UI autocapture at `origin/main`
  `df398aa349a285b49f31deeac34d1804d7412ee2` (only error autocapture), so the requirement does not
  apply to it today. posthog-flutter and posthog-kmp follow the SDKs they wrap.
- No compliance scores are re-scored here; they are re-scored when the SDK changes are audited.

## Open questions for human review

- The SSN pattern drops any nine-digit value, including a nine-digit order id. The browser has
  behaved this way for years and React Native copied it, so the requirement states it, but it is a
  false-positive cost worth a second opinion.
- Whether posthog-ios should adopt the same rule, or a narrower one suited to UIKit labels, is left
  to the iOS owners. The requirement's applicability sentence names SDKs that capture UI values, so
  posthog-ios is in scope and currently diverges.
