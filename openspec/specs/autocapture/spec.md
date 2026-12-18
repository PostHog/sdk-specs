# Autocapture Specification

## Purpose

Autocapture is a client-side integration that automatically records user interface interactions without requiring callers to invoke `capture(...)` for every click, tap, control change, or gesture. It is intended to provide coarse interaction analytics by observing platform UI events, extracting a sanitized element hierarchy, and emitting normal analytics events through the SDK capture pipeline.

This component is separate from public `capture(...)`, `screen(...)`, session replay, surveys, exception autocapture, and application lifecycle capture. It may be installed alongside those systems, but its canonical event is `$autocapture` for UI interactions. Platform-specific rage-click/dead-click extensions may emit related events such as `$rageclick`, but those are supplemental to the core autocapture interaction path.

## Applicability

Client SDKs that can observe UI interactions in the host runtime. The canonical behavior is grounded in browser DOM autocapture, React Native touch autocapture, and iOS/UIKit autocapture. Server SDKs are outside this component's scope because they do not own a UI event stream. Client SDKs that only provide automatic screen-view or lifecycle capture, but no generic interaction autocapture, should document that generic interaction autocapture is unsupported rather than treating `screen(...)` or lifecycle events as a replacement.

## Configuration surface

Autocapture is configured during SDK setup. The exact option names and defaults vary by platform, but canonical implementations provide a way to disable interaction collection and to tune what element metadata is captured.

```ts
type AutocaptureConfig =
  | boolean
  | {
      // Whether to capture interaction events for this platform/runtime.
      captureTouches?: boolean
      captureElementInteractions?: boolean

      // Element matching and privacy controls.
      noCaptureSelectorOrProp?: string
      allowlist?: string[]
      ignorelist?: string[]
      elementAttributeIgnorelist?: string[]
      maskText?: boolean
      maskElementAttributes?: boolean

      // Element labelling and payload-size controls.
      customLabelProp?: string
      maxElementsCaptured?: number
      propsToCapture?: string[]
    }
```

Browser SDKs commonly expose a top-level `autocapture` option plus DOM-specific selector, URL, text, and attribute controls. React Native exposes provider-level `autocapture` options for touch capture and label/ignore props. iOS exposes `captureElementInteractions` and view-label APIs, with swizzling required for the integration to install.

## Behavior

When enabled, the SDK installs platform event observers during setup and processes each eligible interaction as follows:

1. **Observe platform UI events**
   - Browser SDKs attach DOM listeners for interaction events such as `click`, `change`, and `submit`, with optional copy/cut capture and rage-click detection.
   - React Native provider-based setup listens for captured touch-end events and walks the React component/Fiber ancestry for the touched target.
   - iOS installs swizzled UIKit hooks for controls, gesture recognizers, scroll views, picker delegates, and text-editing notifications.
2. **Filter ineligible events**
   - Do not capture when autocapture is disabled by local config, remote config, opt-out/disabled instance state, unsupported runtime checks, or missing event targets.
   - Respect explicit no-capture markers on the target or ancestor chain (`ph-no-capture`-style classes/props or platform-specific view markers).
   - Ignore sensitive controls such as password fields and other platform-marked secure inputs, and filter sensitive values out of the captured metadata by the rules of "Autocapture value sensitivity filtering".
   - Apply allowlists/ignorelists, URL filters, content filters, and maximum hierarchy sizes where configured.
3. **Build element metadata**
   - Walk from the target element/view/component toward its ancestors until the platform-specific root or configured maximum is reached.
   - Include a sanitized hierarchy representation. Browser and iOS provide an `$elements_chain` string; browser and React Native may provide an `$elements` array of element objects.
   - Include stable non-sensitive metadata such as tag/class/type names, configured labels, selected safe attributes/props, hierarchy positions, and safe visible text.
   - Include interaction metadata such as `$event_type`, touch coordinates, current screen name, selected content for copy/cut capture, or external-link URL when available.
4. **Emit analytics**
   - Emit `$autocapture` through the ordinary SDK capture/enqueue pipeline with the current distinct id and standard SDK context.
   - Autocapture events should inherit consent/opt-out gating, super-property/context enrichment, before-send hooks, queueing, batching, retry, and debug logging behavior unless a wrapper documents that it bypasses a wrapper-layer hook.
   - Supplemental interaction classifiers such as rage-click detection may emit their own fixed event names while reusing the same target filtering and element-metadata model.

## State & lifecycle

- The integration is installed during setup when the relevant local/remote gates allow it.
- Browser autocapture waits for remote configuration before enabling by default unless flag loading is disabled; it persists and caches the server-side `autocapture_opt_out` state.
- React Native touch autocapture is provider-owned; it is enabled by provider render options and is tied to the provider's React event handler lifecycle.
- iOS autocapture is process-global because UIKit swizzling is global; only one autocapture event processor should be active at a time, and uninstall should remove hooks or clear the processor where possible.
- The component does not own long-lived identity or session state. It reads the current SDK identity/session/context from the normal capture pipeline at event time.

## Error handling

Autocapture must not crash the host application. Failures while inspecting event targets, styles, attributes, component props, or view hierarchies should be swallowed or logged in debug mode and should drop only the affected autocapture event or field. If a target cannot be resolved or no useful element metadata remains after filtering, no event should be emitted.

## Concurrency & ordering guarantees

Autocapture preserves the host runtime's event ordering only up to the SDK queue boundary. It should enqueue each accepted interaction in the order the observer processes it, but network delivery follows the SDK's normal batching/retry guarantees.

High-frequency controls should be debounced or otherwise constrained where the platform can identify them, so sliders, scroll views, and similar controls do not emit unbounded interaction streams. Repeated setup should avoid installing duplicate DOM listeners, React handlers, or global swizzles.

## Interactions

- **Capture pipeline**: autocapture events are ordinary analytics captures with a fixed event name and generated properties.
- **Consent gating**: local opt-out/disabled state and server-side remote gates should prevent autocapture emission.
- **Persistent storage / remote config**: browser implementations may persist server-side autocapture opt-out state; other platforms may rely on setup-time config.
- **Session replay privacy**: no-capture and masking markers can overlap with replay privacy markers, but autocapture should still apply its own event-filtering and text/attribute sanitization.
- **Screen tracking**: current screen/route names may be added to autocapture properties, but automatic screen-view events remain part of the separate `screen(...)` / screen-view tracking surface.
- **Application lifecycle**: foreground/background/install/update telemetry is separate from interaction autocapture.

## Requirements

### Requirement: Canonical autocapture behavior

The SDK SHALL implement the canonical `autocapture` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

For eligible tap/touch interactions captured by mobile touch autocapture (including Android, iOS, and React Native), the SDK SHALL emit `$event_type: touch`. For eligible browser click interactions, the SDK SHALL emit `$event_type: click`, including clicks captured by React Native Web. These values describe the captured interaction, not merely the SDK name: other supported interactions retain their platform-specific event types (for example, browser `change`/`submit` or iOS `value_changed`/`swipe`). The event name SHALL remain `$autocapture`.

#### Scenario: Eligible browser click emits an autocapture event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user clicks a browser element described by:
  | field      | value        |
  | tag        | button       |
  | label      | Sign up      |
  | screen     | Home         |
- **THEN** one event named "$autocapture" should be enqueued
- **AND** the enqueued event properties should include:
  | property       | value   |
  | $event_type    | click   |
  | $screen_name   | Home    |
- **AND** the enqueued event should include sanitized element hierarchy metadata

#### Scenario: Eligible mobile touch emits an autocapture event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user taps a mobile element handled by touch autocapture described by:
  | field      | value        |
  | tag        | button       |
  | label      | Sign up      |
  | screen     | Home         |
- **THEN** one event named "$autocapture" should be enqueued
- **AND** the enqueued event properties should include:
  | property       | value   |
  | $event_type    | touch   |
  | $screen_name   | Home    |
- **AND** the enqueued event should include sanitized element hierarchy metadata

#### Scenario: No-capture markers suppress autocapture
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with an element marked no-capture
- **THEN** no event named "$autocapture" should be enqueued

#### Scenario: Sensitive input values are not captured
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** the user interacts with a password input containing "secret-password"
- **THEN** no enqueued autocapture property should contain "secret-password"

#### Scenario: Repeated setup does not install duplicate autocapture observers
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and autocapture enabled
- **WHEN** setup is called again with autocapture enabled
- **AND** the user interacts with an element described by:
  | field | value  |
  | tag   | button |
- **THEN** exactly one event named "$autocapture" should be enqueued for that interaction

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
