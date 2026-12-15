# Surveys Specification

## Purpose

`surveys` is the client-side subsystem that loads survey definitions, decides which surveys are eligible for the current user/device/context, renders survey UI, records local presentation state, and emits standardized survey interaction events.

It exists so SDKs can show in-product survey prompts without every application rebuilding targeting, seen-state, branching, response formatting, and event emission on top of generic `capture(...)` calls.

## Applicability

`client` — surveys are implemented in browser/mobile/UI SDKs where the SDK can render or delegate UI and observe user interaction. Server SDKs may evaluate feature flags or send survey-like events manually, but they do not own an ambient survey display lifecycle.

## Public signature(s)

No single canonical public API. Typical surfaces are a mix of public methods, providers, integrations, and delegates:

```ts
// browser-style public API
onSurveysLoaded(callback: (surveys, context) => void): () => void
getSurveys(callback, forceReload?): void
getActiveMatchingSurveys(callback, forceReload?): void
renderSurvey(surveyIdOrSurvey, selector, properties?): void
displaySurvey(surveyId, options): void
cancelPendingSurvey(surveyId): void

// mobile/wrapper-style lifecycle
installSurveyIntegration(client): void
onSurveysLoaded(surveys): void
getActiveMatchingSurveys(): Survey[]
renderSurvey(displaySurvey, onShown, onResponse, onClosed): void

// React/React Native wrapper-style API
<PostHogSurveyProvider client? ...>{children}</PostHogSurveyProvider>
<SurveyModal ... />
```

## Behavior

1. **Initialize only when surveys are enabled.** The subsystem is installed or loaded during SDK setup when surveys are enabled by local config and/or remote config. If disabled, it returns empty results or no-ops rather than rendering UI.
2. **Load survey definitions.** Implementations fetch or receive survey definitions from the PostHog surveys/remote-config path, cache them in memory and sometimes persistence, and dedupe in-flight loads where applicable.
3. **Wait for dependent state.** Survey eligibility commonly depends on feature flags, remote config, SDK readiness, consent state, and platform lifecycle callbacks. Wrappers should wait for those prerequisites before selecting a survey.
4. **Track local seen/in-progress state.** SDKs remember which surveys have been seen, dismissed, responded to, or are currently in progress so that the same prompt is not repeatedly shown unless the survey explicitly allows repeated activation.
5. **Filter active matching surveys.** Eligibility checks include active/running status, device type, wait-period rules, linked/targeting/internal feature flags, optional event/action activation conditions, and platform-specific display constraints. Non-web/native SDKs MUST exclude surveys whose only display-targeting conditions are web-only (a CSS `selector` and/or `url` match) — those conditions are unevaluable outside a browser DOM, so displaying such a survey natively renders an inert prompt with no working targeting.
6. **Handle event activation.** For surveys activated by a captured event or DOM/native action, the survey subsystem maps event/action conditions to survey ids and marks matching surveys as activated when an observed event satisfies the configured filters.
7. **Render through a platform UI layer.** Browser implementations render Preact/shadow-DOM survey UI or inline/popover widgets. Mobile SDKs convert raw survey definitions into display models and delegate rendering to native or React Native UI components. An optional leading intro screen and trailing confirmation message may bracket the question flow without being questions themselves — see the *Survey intro screen* requirement below.
8. **Allow only one active prompt unless explicitly designed otherwise.** Implementations keep active/focus state so multiple eligible popovers are queued or skipped while another survey is displayed.
9. **Apply branching and response-key compatibility.** Survey response handling computes the next question from branching rules and writes both current question-id response keys and legacy index-based keys when required for backward compatibility.
10. **Emit standardized events through the normal capture pipeline.** Survey UI emits fixed events such as `survey shown`, `survey sent`, `survey dismissed`, and, where supported, `survey abandoned`. These events include survey id/name/iteration metadata, response properties, `$survey_questions`, and `$set` interaction markers.
11. **Reset survey local state on SDK reset when supported.** Client resets may clear seen/in-progress survey storage so future users on the same device do not inherit the previous user's survey state.

## State & lifecycle

### State read

- survey definitions from remote config or the surveys API
- feature-flag values used by survey targeting
- device/platform type
- seen-survey and in-progress-survey storage
- event/action activation state
- current active survey and current question index
- collected responses for the active survey
- SDK readiness, consent, and lifecycle state

### State written

- cached survey list
- seen-survey keys, written on submit or dismiss, and the device-wide last-seen survey date, written on show
- in-progress response state
- active survey/focus state
- event-activated survey ids
- emitted survey interaction events
- optional UI delegate/provider state

### Lifecycle behavior

- **Setup:** installed as an extension/integration/provider only when the SDK and config enable surveys.
- **Remote-config update:** updates cached survey definitions and may rebuild event-to-survey activation maps.
- **App/page lifecycle:** foreground/layout/page-unload hooks can trigger survey display checks or abandoned-event emission.
- **User interaction:** the shown callback, running against the already-active survey, writes the device-wide last-seen survey date and emits `survey shown`; response/close callbacks update seen state, responses, and emit `survey sent` / `survey dismissed`.
- **Reset/teardown:** reset clears local survey history in SDKs that own survey storage; integration uninstall/provider unmount should remove listeners or stop rendering active UI.

## Error handling

- Disabled surveys return empty lists or no-op display attempts.
- Missing survey extension/UI support logs warnings or errors and reports load failure context to callbacks where the public API supports it.
- Failed network or remote-config survey loads return empty surveys plus error context, or keep using previously cached values if the platform exposes them.
- Missing clients/providers prevent event capture and should avoid crashing the application UI.
- Invalid survey ids, unsupported survey types, question types the SDK cannot display, or missing render targets log and return without emitting interaction events.

## Concurrency & ordering guarantees

- Concurrent survey loads should be deduped or serialized where supported so callbacks observe one consistent result set.
- Survey caches and active-survey state should be lock-protected or serialized on platforms with multithreaded lifecycle callbacks.
- A survey should be marked active before its shown/response/closed callbacks can mutate response state.
- `survey shown` should precede `survey sent` / `survey dismissed` for a displayed prompt; a survey should be marked seen when it is submitted or dismissed, while the device-wide last-seen survey date is written when the survey is shown.
- Only completed submissions should clear in-progress state and emit completed-response properties; abandonment should be emitted at most once per in-progress survey.

## Interactions

- **`capture`** — all survey interaction telemetry is emitted through the normal capture pipeline.
- **feature flags / remote config** — survey definitions and eligibility are commonly delivered with remote config and gated by linked/internal feature flags.
- **persistent storage** — stores survey definitions, seen keys, the last-seen survey date, and in-progress response state.
- **reset** — clears survey seen/in-progress state and the last-seen survey date in SDKs that own that state.
- **consent gating** — browser surveys avoid loading in cookieless mode without consent.
- **session replay** — browser survey events can include a session replay URL on sent/dismissed/abandoned events.
- **wrapper UI layers** — React Native and mobile SDKs expose provider/delegate components that translate internal survey state into framework-native UI.

## Requirements

### Requirement: Canonical surveys behavior

The SDK SHALL implement the canonical `surveys` behavior described by this spec. Implementations MAY adapt method names, parameter casing, type syntax, and lifecycle hooks to platform idioms where this spec explicitly allows variation, but MUST preserve the observable outcomes in the scenarios below.

#### Scenario: Survey definitions are loaded and cached
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the mock server will return surveys:
  | id       | name       | active |
  | survey-1 | NPS Survey | true   |
- **WHEN** surveys are loaded
- **THEN** cached surveys should include survey "survey-1"

#### Scenario: Web-only-conditioned surveys are excluded on non-web SDKs (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK is running on a non-web platform
- **AND** cached surveys include an active survey "survey-1" whose only display condition is a CSS selector or URL match
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should not be invoked for survey "survey-1"

#### Scenario: Eligible survey is shown once per presentation rules
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"
- **WHEN** survey "survey-1" is dismissed
- **AND** survey eligibility is evaluated again
- **THEN** survey display callback should not be invoked again for survey "survey-1"

#### Scenario: Survey response captures a survey sent event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" is visible
- **WHEN** the user submits survey "survey-1" with response "Great"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event properties should include:
  | property   | value    |
  | $survey_id | survey-1 |
  | $survey_response | Great |

#### Scenario: Surveys respect opt-out state
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** analytics capture is opted out
- **WHEN** surveys are loaded
- **THEN** no survey response or display event should be enqueued

### Requirement: Survey intro screen

The SDK SHALL support an optional intro screen shown before the first survey question, configured
via `SurveyAppearance` fields: `displayIntroScreen` (off by default), `introScreenHeader`,
`introScreenDescription`, `introScreenDescriptionContentType`, and `introScreenButtonText`. The
intro screen is a leading mirror of the existing trailing confirmation ("thank you") message,
letting survey authors set context before question 1 without recording a throwaway first
question.

Advancing past the intro screen SHALL NOT emit any capture event, SHALL NOT record a survey
response, and SHALL NOT affect completion or partial-response accounting for the survey.
Question indices SHALL be unaffected by the intro screen's presence — the first real question
keeps its natural index whether or not an intro screen precedes it.

The intro screen SHALL be skipped (the survey starts directly at its first question or
confirmation branch) when either of the following holds:

- the survey is resumed with existing in-progress answers, including answers sourced from a
  URL-prefilled response; or
- the current user has already completed the survey, in which case the confirmation branch takes
  precedence over the intro screen.

Dismissing the intro screen (e.g. via a close/X control) SHALL emit the survey's normal
`survey dismissed` event, the same as dismissing the survey at any other point.

Intro screen copy fields SHALL be translatable using the same per-language translation mechanism
already used for other survey appearance and confirmation-message fields.

#### Scenario: Intro screen is shown before the first question when enabled
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `displayIntroScreen` set to true
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered
- **THEN** the intro screen should be shown before the first question

#### Scenario: Intro screen is off by default
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" does not set the `displayIntroScreen` appearance field
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered
- **THEN** the first question should be shown immediately with no intro screen

#### Scenario: Advancing the intro screen records no response and no event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `displayIntroScreen` set to true
- **AND** the intro screen for survey "survey-1" is currently shown
- **WHEN** the user advances past the intro screen
- **THEN** no event should be enqueued
- **AND** no response should be recorded for survey "survey-1"
- **AND** the first question should now be shown

#### Scenario: Intro screen is skipped for a resumed in-progress survey
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `displayIntroScreen` set to true
- **AND** survey "survey-1" has an in-progress response already recorded
- **WHEN** survey "survey-1" is rendered
- **THEN** the intro screen should not be shown
- **AND** the survey should resume at its in-progress question

#### Scenario: Dismissing the intro screen emits survey dismissed
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `displayIntroScreen` set to true
- **AND** the intro screen for survey "survey-1" is currently shown
- **WHEN** the user dismisses survey "survey-1" from the intro screen
- **THEN** one event named "survey dismissed" should be enqueued

### Requirement: Surveys with undisplayable questions are not shown

A survey SHALL be displayed only when the SDK can display **every** question in it. When a survey
contains a question whose type the SDK cannot display — typically a question type the API gained
after that SDK version shipped — the SDK SHALL treat the whole survey as not displayable: it SHALL
log the reason and return without displaying any part of the survey and without emitting `survey
shown` or any other survey interaction event. A survey skipped this way SHALL NOT be marked seen,
and skipping it SHALL NOT write a seen key or the device-wide last-seen survey date, so a later SDK
version that can display the question type is still able to show it. A skipped survey SHALL NOT
prevent another eligible survey from being displayed.

The SDK SHALL NOT display only the subset of questions it can display. Question identity, branching,
and response keys are computed against the survey's full question list, so a partial display
desynchronizes the displayed question from that list: after the last displayed question the SDK
branches to a question that is not on screen, leaving an inert prompt and no completed `survey sent`
event.

Where the SDK exposes a public renderability check (a `canRenderSurvey`-style API), that check SHALL
report such a survey as not displayable, so a caller that asks before displaying gets the same
answer as the display path. SDKs that delegate display to a host UI layer (custom, wrapper, or
framework-native renderers) SHALL apply the check on the shared path that feeds those renderers
rather than in each renderer.

#### Scenario: Survey containing an undisplayable question type is not shown
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **AND** survey "survey-1" contains a question whose type the SDK cannot display
- **AND** cached surveys include an active survey "survey-2" eligible for the current user
- **AND** every question in survey "survey-2" has a type the SDK can display
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should not be invoked for survey "survey-1"
- **AND** no survey response or display event should be enqueued for survey "survey-1"
- **AND** survey display callback should be invoked for survey "survey-2"

#### Scenario: A skipped survey is not marked seen
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **AND** survey "survey-1" contains a question whose type the SDK cannot display
- **WHEN** survey eligibility is evaluated
- **THEN** survey "survey-1" should not be marked seen
- **AND** the device-wide last-seen survey date should not be written

#### Scenario: A survey whose questions are all displayable is unaffected
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **AND** every question in survey "survey-1" has a type the SDK can display
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"

### Requirement: Survey popup delay

The SDK SHALL honor a survey's popup delay (`appearance.surveyPopupDelaySeconds`, in seconds)
when the survey definition carries one.
When the delay is a positive number, the SDK SHALL wait that long after deciding to display the
survey before the survey reaches the screen. When the delay is missing, zero, or negative, the SDK
SHALL display the survey immediately; a negative value is clamped to zero and never means "never
show".

The SDK SHALL reserve the survey as the pending prompt **before** the wait starts, not when it is
finally shown. While a survey is reserved, the SDK SHALL NOT display a second copy of it or another
eligible survey, and a repeat of the condition that selected it — the same trigger event captured
again, or another eligibility pass — SHALL NOT restart the wait. The wait is therefore measured from
the first trigger, so a trigger event that keeps firing faster than the delay cannot keep the survey
from being shown. The existing rule that only one prompt is active at a time applies from the moment
of reservation, not from the moment of display.

A survey that has not reached the screen has not been shown. Until it is displayed, the SDK SHALL
NOT emit `survey shown` and SHALL NOT mark the survey seen or write the device-wide last-seen survey
date. If the pending survey is dropped before it is displayed — hidden or cancelled by the
application, superseded, or skipped because the SDK can no longer display it — the SDK SHALL emit
neither `survey shown` nor `survey dismissed` for it, SHALL NOT mark it seen, and SHALL release the
reservation so a later survey can be displayed. The reservation SHALL also be released when the
survey is displayed, and on reset or teardown of the surveys subsystem.

When the delay elapses, the SDK SHOULD re-check that the survey is still eligible before displaying
it, because eligibility can change while the wait runs down (for example an `identify` that reloads
a targeting flag), and SHOULD release the reservation without displaying the survey when it is not.

SDKs that delegate display to a host UI layer (a native delegate, a wrapper, or a framework-native
renderer) SHALL require that layer to report back for every survey handed to it, either as shown or
as closed. A host that silently drops a survey leaves the reservation held and blocks every later
survey until reset, so a host that cannot display the survey SHALL report it closed; closing a
survey before it was shown does not mark it seen and emits no interaction event.

An SDK MAY refine where the wait starts, as the browser does, by resuming the wait from the moment
the survey's trigger fired rather than restarting it on each page load, clamping the elapsed time at
zero so a backwards clock adjustment cannot stretch the wait. An SDK MAY also let an explicit
programmatic display call bypass the configured delay. Neither is required.

#### Scenario: A survey with a popup delay is not shown until the delay elapses
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **AND** survey "survey-1" has a popup delay of 3 seconds
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should not be invoked for survey "survey-1"
- **AND** no event named "survey shown" should be enqueued
- **WHEN** the SDK clock advances by "3 seconds"
- **THEN** survey display callback should be invoked for survey "survey-1"

#### Scenario: A repeat trigger during the delay does not restart it or show the survey twice
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **AND** survey "survey-1" is activated by the event "trigger_event"
- **AND** survey "survey-1" has a popup delay of 3 seconds
- **WHEN** the event "trigger_event" is captured
- **AND** the SDK clock advances by "2 seconds"
- **AND** the event "trigger_event" is captured again
- **AND** the SDK clock advances by "1 second"
- **THEN** survey display callback should be invoked for survey "survey-1"
- **AND** exactly one event named "survey shown" should be enqueued

#### Scenario: A missing or zero popup delay shows the survey immediately
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **AND** survey "survey-1" has no popup delay
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"

#### Scenario: A pending survey dropped before it is shown is not seen and emits no events
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user
- **AND** survey "survey-1" has a popup delay of 3 seconds
- **WHEN** survey eligibility is evaluated
- **AND** survey "survey-1" is dropped before it is displayed
- **AND** the SDK clock advances by "3 seconds"
- **THEN** survey display callback should not be invoked for survey "survey-1"
- **AND** no event named "survey shown" should be enqueued
- **AND** no event named "survey dismissed" should be enqueued
- **AND** survey "survey-1" should not be marked seen
- **AND** the device-wide last-seen survey date should not be written

### Requirement: The survey wait period starts when a survey is shown

The SDK SHALL gate repeat display on two distinct pieces of persisted state: a **per-survey seen
key**, and a single device-wide **last-seen survey date**. They are written at different moments and
SHALL NOT be collapsed into one.

The SDK SHALL write the device-wide last-seen survey date when a survey is shown — at the point the
survey becomes visible, before or alongside the `survey shown` event — and SHALL NOT defer that
write to submit or dismiss. Submit and dismiss SHALL NOT move the date; the wait period runs from
the show. A survey's `seenSurveyWaitPeriodInDays` condition SHALL be evaluated against that date, so
showing any survey starts the wait period for every survey that carries one.

The wait-period check applies to automatic display and to programmatic display that respects survey
conditions. An explicit condition override, such as `displaySurvey` with `ignoreConditions: true` or
`renderSurvey`, bypasses eligibility by design, including the wait period. This requirement does not
change those overrides.

The per-survey seen key is unchanged: it SHALL still be written only when the survey is submitted or
dismissed. Showing a survey SHALL NOT mark it seen, so an unanswered survey without a wait period
can come back.

Deferring the date to submit or dismiss loses the wait period whenever a display does not reach
either: if the application terminates while a survey is on screen, the next launch sees no last-seen
date and can show another survey immediately.

A survey resumed from persisted in-progress response state SHALL be subject to the wait period like
any other display, because the earlier show already wrote the date. An SDK SHALL NOT exempt
in-progress surveys from the check.

Where the SDK serializes active-survey state, the write SHALL happen within that serialization and
SHALL be skipped if a `reset` has occurred since the display decision, so a `reset` that lands
between the display decision and the write cannot be followed by a stale date. `reset` SHALL clear
the last-seen survey date along with the rest of locally owned survey history.

#### Scenario: Showing a survey starts the wait period and it survives a restart
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with a seen-survey wait period of 7 days
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"
- **WHEN** the SDK is restarted against the same persistent storage without survey "survey-1" being submitted or dismissed
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with a seen-survey wait period of 7 days
- **AND** cached surveys include an active survey "survey-2" eligible for the current user with a seen-survey wait period of 7 days
- **AND** survey eligibility is evaluated
- **THEN** survey display callback should not be invoked for survey "survey-1"
- **AND** survey display callback should not be invoked for survey "survey-2"
- **WHEN** cached surveys include an active survey "survey-3" eligible for the current user with no seen-survey wait period
- **AND** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-3"

#### Scenario: Dismissing a survey does not move the wait period
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with a seen-survey wait period of 7 days
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"
- **WHEN** the SDK clock advances by "2 days"
- **AND** survey "survey-1" is dismissed
- **AND** the SDK clock advances by "6 days"
- **AND** the SDK is restarted against the same persistent storage
- **AND** cached surveys include an active survey "survey-2" eligible for the current user with a seen-survey wait period of 7 days
- **AND** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-2"

#### Scenario: Reset clears the last-seen survey date
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with a seen-survey wait period of 7 days
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"
- **WHEN** reset is called
- **AND** the SDK is restarted against the same persistent storage
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with a seen-survey wait period of 7 days
- **AND** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"

#### Scenario: Showing a survey does not mark it seen
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with no seen-survey wait period
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"
- **AND** survey "survey-1" should not be marked seen
- **WHEN** the SDK is restarted against the same persistent storage without survey "survey-1" being submitted or dismissed
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with no seen-survey wait period
- **AND** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"

#### Scenario: A resumed in-progress survey waits out its wait period
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with a seen-survey wait period of 7 days
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-1"
- **WHEN** a partial response is recorded for survey "survey-1"
- **AND** the SDK is restarted against the same persistent storage without survey "survey-1" being submitted or dismissed
- **AND** cached surveys include an active survey "survey-1" eligible for the current user with a seen-survey wait period of 7 days
- **AND** survey eligibility is evaluated
- **THEN** survey display callback should not be invoked for survey "survey-1"
- **WHEN** cached surveys include an active survey "survey-3" eligible for the current user with no seen-survey wait period
- **AND** survey eligibility is evaluated
- **THEN** survey display callback should be invoked for survey "survey-3"

### Requirement: The local surveys option defaults to enabled

A client SDK SHALL default its local surveys switch to enabled. The switch is the configuration
option that turns the surveys subsystem on and off locally: `surveys`, or an inverted
`disableSurveys` / `disable_surveys`. An application that sets no option SHALL get the surveys
subsystem installed and survey definitions loaded under "Canonical surveys behavior", and the
project's remote configuration SHALL decide whether any survey is delivered to it.

The local switch is a kill switch, not the feature's on-ramp. A project with no surveys, or with
surveys turned off in its project settings, sends no survey definitions, so an enabled default
neither renders UI nor adds a request beyond the remote-config load the SDK already makes. An
application that sets the switch off SHALL still get a disabled subsystem: it returns empty
results or no-ops rather than rendering UI, as the narrative above requires.

Where an SDK renders survey UI through a renderer or delegate that the application installs
separately, the enabled default SHALL NOT make the SDK do survey matching work while no renderer
is installed. With only a no-op default delegate in place, the SDK SHALL keep the loaded survey
definitions and SHALL skip eligibility matching, so no `$feature_flag_called` event is emitted
for a survey's linked feature flag and no survey property filters run over captured events, for a
survey the application cannot display. Installing a renderer or delegate SHALL resume matching
under the normal eligibility rules.

#### Scenario: Surveys are enabled when the application sets no option (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and no surveys option set
- **AND** the mock server will return surveys:
  | id       | name       | active |
  | survey-1 | NPS Survey | true   |
- **WHEN** surveys are loaded
- **THEN** cached surveys should include survey "survey-1"

#### Scenario: An explicit local off disables the subsystem (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys disabled
- **AND** the mock server will return surveys:
  | id       | name       | active |
  | survey-1 | NPS Survey | true   |
- **WHEN** surveys are loaded
- **THEN** cached surveys should be empty

#### Scenario: An enabled default does no matching work without a renderer (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and no surveys option set
- **AND** the SDK has no survey renderer or delegate installed
- **AND** cached surveys include an active survey "survey-1" linked to feature flag "survey-flag"
- **WHEN** survey eligibility is evaluated
- **THEN** survey display callback should not be invoked for survey "survey-1"
- **AND** no event named "$feature_flag_called" should be enqueued

### Requirement: Survey eligibility flag reads emit no usage event

The SDK SHALL NOT send the feature flag usage event (`$feature_flag_called`) when it reads a
feature flag to decide whether a survey is eligible. This applies to every eligibility read,
whichever field of the survey definition carried the key — the linked flag, the targeting flag, the
internal targeting flag, or an entry in `feature_flag_keys` — and whatever the key's prefix.

The usage event is deduped once per flag value, and on web the dedupe persists across page loads.
An SDK-internal read that sends the event spends that slot, so a later read by the application sends
nothing, and an experiment that exposes users from the event counts a user the application never
exposed (PostHog/posthog-js#6138). The SDK SHALL therefore read the flag in a way that sends no
event and does not mark the dedupe of `feature-flag-called-tracker`. The SDK SHALL NOT replace the
event with a marker property or a separate event.

The separate read that resolves a linked flag's **variant** SHALL also send no usage event.

The suppression is per read. It SHALL NOT change the client-level flag event setting, and the
application's own read of the same flag SHALL still send its usage event under that setting and
the dedupe, whether or not a survey read the flag first. A flag that only surveys read therefore
has no usage event, and the project's flag usage (last called) shows nothing for it. This is
accepted.

This requirement applies to SDKs that own a survey display lifecycle. Wrapper SDKs whose survey
eligibility runs inside the SDK they wrap conform through that SDK.

Reference: posthog-js `origin/main` `90117b1089d96f13183540e1c1f7664a7c6800ba`
(`packages/browser-common/src/surveys-renderer.tsx:807-809` reads the key with
`send_event: !flagKey.startsWith(SURVEY_TARGETING_FLAG_PREFIX)`, which suppresses only the
`survey-targeting-` prefix, and `:812` reads the variant with `send_event: false`). The pending
posthog-js change sends `send_event: false` for every key. Today only the `survey-targeting-` prefix is silent there, and
every other key still sends the event. An SDK that implements the prefix rule only, such as
posthog-android (`matchesFeatureFlags` at the SHA recorded in `compliance/posthog-android.md`; the prefix rule came from PostHog/sdk-specs#181), needs the same change.

Covering tests: posthog-js `packages/browser-common/tests/surveys-integration.spec.ts:975`
(a regular key), `:1014` (a key without the prefix) and `:1021` (a key with the prefix inside it), each
asserting `send_event: true`; the pending change
flips these three to `send_event: false`. The `survey-targeting-` prefix tests in the same
`describe` already assert `send_event: false`.

#### Scenario: A targeting flag read emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key                     | value |
  | survey-targeting-abc123 | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the targeting flag "survey-targeting-abc123"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "survey-targeting-abc123"

#### Scenario: An ordinary linked flag read emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: A key that only contains the old prefix emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key                            | value |
  | legacy-survey-targeting-abc123 | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "legacy-survey-targeting-abc123"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "legacy-survey-targeting-abc123"

#### Scenario: A feature_flag_keys entry emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" whose feature_flag_keys include "beta-program"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: A targeting flag without the prefix emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key            | value |
  | beta-targeting | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the targeting flag "beta-targeting"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-targeting"

#### Scenario: An internal targeting flag read emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key                     | value |
  | internal-beta-targeting | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the internal targeting flag "internal-beta-targeting"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "internal-beta-targeting"

#### Scenario: A linked flag variant lookup emits no usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | test  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program" matching variant "test"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: The application read of the same flag still emits a usage event
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are enabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program"
- **WHEN** survey eligibility is evaluated
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"
- **WHEN** get feature flag "beta-program" is called
- **THEN** exactly one event named "$feature_flag_called" should be enqueued for flag "beta-program"

#### Scenario: Globally disabled flag events stay disabled for the application read
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** feature flag events are disabled
- **AND** cached feature flags are:
  | key          | value |
  | beta-program | true  |
- **AND** cached surveys include an active survey "survey-1" gated by the linked flag "beta-program"
- **WHEN** survey eligibility is evaluated
- **AND** get feature flag "beta-program" is called
- **THEN** no event named "$feature_flag_called" should be enqueued for flag "beta-program"

### Requirement: Survey appearance font family

A survey definition's `appearance.fontFamily` names the font its UI SHALL use. An SDK that renders
built-in survey UI SHALL apply the resolved font across the whole survey surface — question text,
description, intro screen, confirmation message, button labels, and text input value and
placeholder — rather than to a subset of that text. Applying it SHALL NOT change any other
appearance attribute the renderer already sets: font sizes, weights, text-style scaling, and colors
are unaffected.

The value is a CSS `font-family` list. A renderer that is not resolving CSS SHALL use only the first
family in that list: the content of a leading quoted name (which may itself contain commas), or
otherwise the text before the first comma, with surrounding whitespace and quotes removed. It SHALL
NOT pass the remaining entries, the separators, or the quotes to its font loader. It SHALL pass the
family name with its original casing to a font loader that resolves names case-sensitively, such as
an app-bundled-font loader. It SHOULD match case-insensitively where the platform's system-font
lookup supports it, and MAY lowercase a name only to match a known lowercase system-font alias.

The field SHALL be treated as unset when it is absent, null, empty or whitespace-only, or when its
first family is empty. An unset field SHALL render in the SDK's default survey font, the font its
survey UI uses when no family is given, so a survey that sets none looks unchanged. A CSS renderer
MAY treat an absent field as `inherit`.

The CSS keyword `inherit` (case-insensitive) is the survey editor's default and means the host's
font. A CSS renderer MAY emit it verbatim so the survey takes the host document's font. A non-CSS
renderer SHALL render it in the font the host application configured for surveys when the SDK
supports such a setting, and otherwise in the SDK's default survey font. The CSS generic family
`system-ui` (case-insensitive) means the platform's system UI font. A non-CSS renderer SHALL render
it in the platform system font, which is the same as the default survey font on platforms whose
default is already the system font. Neither keyword names a family, so a non-CSS renderer MUST NOT
pass either to its font loader.

A named family the platform cannot resolve SHALL fall back to the SDK's default survey font. The
fallback MUST NOT raise into the host application and MUST NOT prevent the survey from being
displayed. A CSS renderer SHALL keep its default font stack after a requested named or generic
family so the fallback happens during font matching, and SHALL NOT append it after `inherit`,
because a CSS-wide keyword cannot be part of a list.

An SDK that does not render surveys itself but builds a display model for a host, wrapper, or
framework-native UI layer SHALL carry `fontFamily` through that model unchanged, including a CSS
list or an `inherit` value, so the rendering layer resolves it under this requirement.

#### Scenario: A survey appearance font family is applied across the survey
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `fontFamily` set to a family the platform can resolve
- **WHEN** survey "survey-1" is rendered
- **THEN** the question text, description, button labels, and text input placeholder should use that family
- **AND** their font sizes, weights, and colors should be unchanged

#### Scenario: A non-CSS renderer uses the first family of a CSS list
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to "\"Times New Roman\", serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the platform font loader should be asked for the family "Times New Roman"
- **AND** no font named "serif" or containing a quote or comma should be requested from the platform font loader

#### Scenario: A quoted first family keeps its commas
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to "\"Georgia, Display\", serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the platform font loader should be asked for the family "Georgia, Display"
- **AND** no font named "Georgia" or "serif" should be requested from the platform font loader

#### Scenario: An empty first family renders the default font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to ", serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font
- **AND** no font named "serif" should be requested from the platform font loader

#### Scenario: A blank font family renders the default font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `fontFamily` set to a whitespace-only string
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font

#### Scenario: The inherit keyword without a host-configured font renders the default font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** the host application has not configured a survey font
- **AND** survey "survey-1" has appearance field `fontFamily` set to "inherit"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font
- **AND** no font named "inherit" should be requested from the platform font loader

#### Scenario: The inherit keyword renders the host-configured survey font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** the SDK supports a host-configured default survey font
- **AND** the host application has configured a default survey font
- **AND** survey "survey-1" has appearance field `fontFamily` set to "inherit"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the host-configured font
- **AND** no font named "inherit" should be requested from the platform font loader

#### Scenario: The system-ui keyword renders the platform system font
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK renders surveys without resolving CSS
- **AND** survey "survey-1" has appearance field `fontFamily` set to "system-ui, sans-serif"
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the platform's system UI font
- **AND** no font named "system-ui" should be requested from the platform font loader

#### Scenario: An unresolvable font family falls back without failing the survey
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has appearance field `fontFamily` set to a family the platform cannot resolve
- **WHEN** survey "survey-1" is rendered
- **THEN** the survey should render in the SDK's default font
- **AND** no error should be raised into the host application
- **AND** survey display callback should be invoked for survey "survey-1"

#### Scenario: A delegated display model carries the font family through
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK delegates survey rendering to a host UI layer
- **AND** survey "survey-1" has appearance field `fontFamily` set to "inherit"
- **WHEN** the display model for survey "survey-1" is built
- **THEN** the display model's `fontFamily` should be "inherit"

### Requirement: Skipped optional survey questions record no answer

An SDK SHALL record an optional question the respondent leaves without an answer as unanswered,
with a null response value, for every question type. This covers the question's Skip action and an
empty submit where the renderer still allows one. It SHALL NOT record an empty
string for an open text question, an empty list for a multiple choice question, or any other
placeholder. The question's response properties on `survey sent` and `survey dismissed` SHALL be
null or omitted. Skipping SHALL discard any answer the respondent entered before skipping.

A response SHALL count as an answer only when it is not null and, for text, contains a
non-whitespace character, and, for a list of choices, contains at least one choice. A rating of `0`
is an answer. A blank text or empty list response SHALL be recorded as unanswered, whether the SDK's
own UI produced it or a host or wrapper renderer passed it to the SDK.

`$survey_partially_completed` on `survey dismissed`, and on `survey abandoned` where the SDK emits
it, SHALL be true only when at least one question has an answer. A survey that the respondent
dismisses or abandons after only skipping questions SHALL be reported with
`$survey_partially_completed` false.

When a survey has partial responses enabled (`enable_partial_responses`), an SDK SHALL NOT send an
intermediate `survey sent` event (`$survey_completed: false`) until at least one question has an
answer, so skipping questions before any answer sends no event. The `survey sent` event for a
completed survey is unaffected.

A skipped question SHALL NOT follow a response-based branch. When the question uses response-based
branching, a skip SHALL continue to the next question, or end the survey if it is the last question.
Other branching types (next question, end, a specific question) SHALL apply to a skip as they do to
an answer.

#### Scenario: Skipping an optional open text question records no answer
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a single optional open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent

#### Scenario: Skipping an optional multiple choice question records no answer
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a single optional multiple choice question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent

#### Scenario: Skipping discards an answer already entered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a single optional open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** the user types "Great" into question "q1"
- **AND** the user skips question "q1"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent

#### Scenario: Dismissing after only skipping is not a partial response
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional open text question "q1" followed by a question "q2"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **AND** survey "survey-1" is dismissed
- **THEN** one event named "survey dismissed" should be enqueued
- **AND** the enqueued event properties should include:
  | property                    | value |
  | $survey_partially_completed | false |

#### Scenario: Dismissing after answering a question is a partial response
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional open text question "q1" followed by a question "q2"
- **AND** survey "survey-1" is visible
- **WHEN** the user submits question "q1" with response "Great"
- **AND** survey "survey-1" is dismissed
- **THEN** one event named "survey dismissed" should be enqueued
- **AND** the enqueued event properties should include:
  | property                    | value |
  | $survey_partially_completed | true  |

#### Scenario: A blank response from a wrapper renderer is recorded as unanswered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK delegates survey rendering to a host UI layer
- **AND** survey "survey-1" has an optional open text question "q1" followed by a question "q2"
- **AND** survey "survey-1" is visible
- **WHEN** the host UI layer submits question "q1" with response ""
- **AND** survey "survey-1" is dismissed
- **THEN** one event named "survey dismissed" should be enqueued
- **AND** the enqueued event property `$survey_response_q1` should be null or absent
- **AND** the enqueued event properties should include:
  | property                    | value |
  | $survey_partially_completed | false |

#### Scenario: Skipping before any answer sends no partial response
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has partial responses enabled
- **AND** survey "survey-1" has an optional open text question "q1" followed by a question "q2"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **THEN** no survey response event should be enqueued for survey "survey-1"
- **AND** question "q2" should now be shown

#### Scenario: A skipped question does not follow a response-based branch
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional single choice question "q1" with choices "A" and an open choice "Other", followed by a question "q2"
- **AND** question "q1" has response-based branching that ends the survey for "Other"
- **AND** survey "survey-1" is visible
- **WHEN** the user skips question "q1"
- **THEN** question "q2" should now be shown
- **AND** no event named "survey sent" with `$survey_completed` true should be enqueued

#### Scenario: A skipped last question with response-based branching ends the survey
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a question "q1" followed by an optional rating question "q2"
- **AND** question "q2" has response-based branching that sends every rating to question "q1"
- **AND** question "q2" is shown
- **WHEN** the user skips question "q2"
- **THEN** one event named "survey sent" should be enqueued
- **AND** the enqueued event properties should include:
  | property          | value |
  | $survey_completed | true  |

### Requirement: Optional survey questions offer a Skip action

An SDK that renders built-in survey UI SHALL offer a distinct Skip control on an optional question,
separate from Submit, for every question type it renders: open text, rating, single choice, and
multiple choice. The Skip control SHALL be shown whether or not the question has an answer, and SHALL
be shown on an optional question that auto-submits (`skipSubmitButton`) on its own, so a question
with no submit button can still be skipped. Activating Skip SHALL record the question as unanswered
under **Skipped optional survey questions record no answer**, discarding any answer already entered.

Submit SHALL be disabled on an optional question until the question has an answer, using the same
definition of an answer as **Skipped optional survey questions record no answer** (not null;
non-whitespace text; a list with at least one choice; a rating of `0` counts). Submit SHALL keep the
survey's own button text (`submitButtonText` / `buttonText`) and SHALL NOT be relabeled as a skip. A
required question and a link question SHALL NOT show a Skip control.

The Skip control's label is the appearance field `appearance.skipButtonText`. When it is absent,
null, empty, or whitespace-only, the label SHALL default to "Skip". `skipButtonText` SHALL be
translatable per language under `translations[lang].skipButtonText`, the same mechanism used for
other survey appearance labels, and a translated label SHALL apply even when the survey sets no
`appearance`.

An SDK that does not render surveys itself but builds a display model for a host, wrapper, or
framework-native UI layer SHALL carry the resolved `skipButtonText` through that model so the
rendering layer shows the same control.

#### Scenario: An optional question shows a Skip control and disables Submit until answered
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** a Skip control should be shown
- **AND** the Submit control should be disabled
- **AND** the Submit control should keep the survey's own submit button text

#### Scenario: An optional auto-submit question still offers Skip
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional single choice question "q1" with appearance field `skipSubmitButton` set to true
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** a Skip control should be shown

#### Scenario: A required question shows no Skip control
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has a required open text question "q1"
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** no Skip control should be shown

#### Scenario: A custom skip button text is used, falling back to "Skip"
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional rating question "q1"
- **AND** survey "survey-1" has appearance field `skipButtonText` set to "Not now"
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** the Skip control's label should be "Not now"

#### Scenario: A blank skip button text defaults to "Skip"
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** survey "survey-1" has an optional rating question "q1"
- **AND** survey "survey-1" has appearance field `skipButtonText` set to a whitespace-only string
- **AND** survey "survey-1" is visible
- **WHEN** survey "survey-1" is rendered at question "q1"
- **THEN** the Skip control's label should be "Skip"

#### Scenario: A display model carries the skip button text through to a host renderer
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token" and surveys enabled
- **AND** the SDK delegates survey rendering to a host UI layer
- **AND** survey "survey-1" has appearance field `skipButtonText` set to "Not now"
- **WHEN** the display model for survey "survey-1" is built
- **THEN** the display model's `skipButtonText` should be "Not now"
