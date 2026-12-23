## ADDED Requirements

### Requirement: Autocapture value sensitivity filtering

An SDK whose autocapture puts values read from the application's user interface on the event SHALL
keep card numbers and social security numbers out of those values. The values in scope are the ones
the application controls: the element's visible text, the attributes or component props the SDK is
configured to capture, the application's capture attributes (`data-ph-capture-attribute-*` and the
platform equivalent), copied or selected content, and a link URL. Values the SDK generates itself —
tag names, hierarchy positions, coordinates, `$event_type`, the screen name — are not in scope, and
neither is the SDK's own label prop or attribute (`ph-label` by default), which is the application's
name for the element and becomes its tag name.

The SDK SHALL apply the following rules to each value in scope:

- **Length limit.** A value longer than 100,000 characters SHALL be dropped without being scanned,
  so one large attribute or text cannot slow an interaction.
- **Card number.** A digit string is a card number when it matches the issuer prefixes of the common
  brands (Visa, Mastercard, Discover, American Express, Diners Club, JCB) and passes the Luhn
  checksum. In visible text the SDK SHALL match over whole digit groups separated by whitespace or
  dashes, joining at most five consecutive groups and at most 16 digits, so a list of unrelated
  numbers is kept and a number written in groups is still found. A match covered by a UUID SHALL NOT
  be treated as a card number.
- **Social security number.** A value is a social security number when the whole value is nine
  digits with optional dashes (`\d{3}-?\d{2}-?\d{4}`). This also drops a nine-digit value that is
  not an SSN, such as an order id; that cost is accepted.
- **Text.** Visible text SHALL lose the card numbers inside it and SHALL lose a whitespace-separated
  token that is itself a card number or a social security number. The rest of the text SHALL be
  kept. Text with nothing to remove SHALL be sent unchanged, including its spacing.
- **Attributes, props and capture attributes.** A value that matches SHALL NOT be captured at all;
  the SDK SHALL NOT send a partially scrubbed attribute value.
- **The element is still captured.** Filtering removes values, not the interaction: the
  `$autocapture` event SHALL still be emitted with the element's remaining metadata.

Where a captured value can carry URL-encoded content (browser attributes and `href`), the SDK SHALL
also check the decoded forms, and SHALL treat a value that is still encoded when decoding stops as a
card number. SDKs whose captured values are never URLs need not implement this decoding.

Filtering SHALL be mandatory. The SDK SHALL NOT offer a configuration option that sends an
unfiltered value, and this requirement applies whatever the SDK's text or attribute masking options
are set to; those options can only remove more.

This requirement is the concrete form of "values that look unsafe to collect" in Behavior step 2. It
applies to SDKs that capture UI-derived values, which today means posthog-js browser and
posthog-react-native (including React Native Web) and posthog-ios. It does not apply to an SDK with
no generic interaction autocapture.

Reference: posthog-js `origin/main` `474856df4de77f36438444a9d5ba9c1b56753c4e`.
`packages/core/src/utils/sensitive-values.ts:4-105` holds the shared rule — the brand patterns, the
Luhn check, the 16-digit and five-group bounds, the UUID guard, `removeCreditCardNumbers`,
`anchoredSSNRegex` and the 100,000-character limit. The browser applies it in
`packages/browser-common/src/utils/autocapture-utils.ts:987-1012` (`shouldCaptureValue`), `:62-88`
(`makeSafeText`) and `:942-953` (the URL-decoding check), from the call sites in
`packages/browser-common/src/autocapture.ts:102`, `:153`, `:167`, `:274` and `:803`. React Native
applies it in `packages/react-native/src/autocapture.tsx:74-89` and `:252-263`
([PostHog/posthog-js#6177](https://github.com/PostHog/posthog-js/pull/6177), building on the
grouped-text removal of [PostHog/posthog-js#6094](https://github.com/PostHog/posthog-js/pull/6094)).

posthog-ios does not conform at `origin/main` `bbdafdaadeb9374c0d8ffe704362eaf1e93e0c59`: its
autocapture skips sensitive text controls
(`PostHog/Autocapture/PostHogAutocaptureEventTracker.swift:545-550`) but never inspects the value,
and `:562-575` only normalizes whitespace, under the "TODO: Filter out or obfuscate strings that
look like sensitive data" at `:560`.

#### Scenario: A card number inside element text is removed and the rest kept
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with an element whose visible text is "Pay with 4111 1111 1111 1111 now"
- **THEN** one event named "$autocapture" should be enqueued
- **AND** no enqueued autocapture property should contain "4111 1111 1111 1111"
- **AND** the captured element text should still contain "Pay with"

#### Scenario: Text with nothing sensitive in it is captured unchanged
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with an element whose visible text is "Card ending 1111"
- **THEN** one event named "$autocapture" should be enqueued
- **AND** the captured element text should equal "Card ending 1111"

#### Scenario: An attribute holding a card number is not captured and the element is
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with an element carrying a captured attribute whose value is "4111111111111111"
- **THEN** one event named "$autocapture" should be enqueued
- **AND** no enqueued autocapture property should contain "4111111111111111"

#### Scenario: A whole-value social security number is not captured
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with an element carrying a captured attribute whose value is "123-45-6789"
- **THEN** one event named "$autocapture" should be enqueued
- **AND** no enqueued autocapture property should contain "123-45-6789"

#### Scenario: A UUID whose digit groups read as a card number is kept
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with an element carrying a captured attribute whose value is a UUID whose digit groups form a Luhn-valid card number
- **THEN** one event named "$autocapture" should be enqueued
- **AND** the captured attribute value should equal the UUID

#### Scenario: An over-length value is dropped without being scanned
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with an element carrying a captured attribute whose value is longer than 100000 characters
- **THEN** one event named "$autocapture" should be enqueued
- **AND** that attribute value should not be captured
