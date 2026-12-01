## ADDED Requirements

### Requirement: Events omit the properties PostHog does not store

PostHog does not store the following top-level event properties: its event store drops them when it writes an event. The SDK SHALL NOT add any of them to an event it builds, whether the value comes from its flag cache, a flags snapshot, `send_feature_flags`, bootstrap data, persisted state, or a property the SDK registers itself.

| Property | What it holds |
| --- | --- |
| `$active_feature_flags` | The keys of the enabled flags. |
| `$feature_flag_payloads` | The payload of every cached flag, on every event. |
| `$feature_flag_payload` | The payload of the flag that a `$feature_flag_called` or `$experiment_exposure` event reports. |
| `$feature_flag_bootstrapped_payload` | The bootstrapped payload of the flag that a `$feature_flag_called` event reports. |
| `$feature_flag_original_payload` | The payload that a local flag override replaced. |
| `$surveys_activated` | The ids of the surveys that an event activated. |
| `$product_tours_activated` | The ids of the product tours that an event activated. |
| `ph_product_tours` | The cached product tour definitions. |
| `$product_tours_enabled_server_side` | The product tours switch from remote config. |

The rule applies to every event the SDK builds, including `$feature_flag_called`, `$experiment_exposure` and a minimized `$feature_flag_called` event. The SDK MAY keep these values in memory or in persistent storage for its own use, such as payload reads and survey or tour display. It keeps them off the event.

`$feature/<key>` is not on the list. Capture SHALL attach `$feature/<key>` wherever the other requirements call for it, including for a flag whose value is the empty string `""`. The event store keeps those values.

A value that the caller supplies under one of these names, in a capture call's properties, in a property the caller registers, or from a `before_send` hook, belongs to the caller. The SDK SHALL NOT remove it, as with any other caller property (see **Caller-supplied event properties take precedence**). The one exception is a minimized `$feature_flag_called` event, whose allowlist in `feature-flag-called-tracker` strips it like any other caller property. The event store still drops it.

The SDK SHALL NOT offer a configuration option that puts these properties back on events.

> Note (non-normative): an SDK release that stops sending these properties ships only after every PostHog project stores its events in the event store that drops them. Until then, a project on the older store can still query the properties.

AI properties such as `$ai_input` and `$ai_output_choices` are not on the list. PostHog stores them with AI events, and `capture-ai` governs when SDKs send them.

#### Scenario: A client event carries flag values but no flag list or payloads (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** cached feature flags are:
  | key       | value | payload           |
  | beta-ui   | true  |                   |
  | checkout  | blue  | {"cta":"Try now"} |
  | legacy-ui | ""    |                   |
- **WHEN** capture is called with event "Signed Up"
- **THEN** one event named "Signed Up" should be enqueued
- **AND** the enqueued event property "$feature/checkout" should equal "blue"
- **AND** the enqueued event property "$feature/legacy-ui" should equal ""
- **AND** the enqueued event should not include property "$active_feature_flags"
- **AND** the enqueued event should not include property "$feature_flag_payloads"

#### Scenario: A server event built from a flags snapshot carries no flag list (@server)
- **GIVEN** a snapshot contains "checkout" with variant "blue" and "new-nav" with value `false`
- **WHEN** an event is captured with the snapshot
- **THEN** the event has `$feature/checkout` equal to "blue"
- **AND** the event has `$feature/new-nav` equal to `false`
- **AND** the event has no `$active_feature_flags` property

#### Scenario: A server event with send_feature_flags carries no flag list (@server)
- **GIVEN** remote evaluation for distinct id "user-123" returns "checkout" with variant "blue"
- **WHEN** an event is captured for "user-123" with `send_feature_flags` enabled
- **THEN** the event has `$feature/checkout` equal to "blue"
- **AND** the event has no `$active_feature_flags` property

#### Scenario: A flag-called event carries no payload (@both)
- **GIVEN** the SDK has the value "blue" and the payload `{"cta":"Try now"}` for the flag "checkout"
- **WHEN** "checkout" is read and `$feature_flag_called` is captured
- **THEN** the event has `$feature_flag` "checkout" and `$feature_flag_response` "blue"
- **AND** the event has no `$feature_flag_payload` property

#### Scenario: An overridden payload stays off the flag-called event (@client)
- **GIVEN** the SDK has the payload `{"cta":"Try now"}` for the flag "checkout"
- **AND** a local override replaced that payload with `{"cta":"Override"}`
- **WHEN** "checkout" is read and `$feature_flag_called` is captured
- **THEN** the event has neither `$feature_flag_payload` nor `$feature_flag_original_payload`

#### Scenario: Survey and tour state stays off events (@client)
- **GIVEN** a survey and a product tour that the event "Clicked Buy" activates
- **AND** the SDK has loaded survey and product tour definitions from remote config
- **WHEN** capture is called with event "Clicked Buy" and then with event "Viewed Cart"
- **THEN** neither event has `$surveys_activated`, `$product_tours_activated`, `ph_product_tours` or `$product_tours_enabled_server_side`

#### Scenario: A caller-supplied value is sent unchanged (@both)
- **GIVEN** the SDK has cached or evaluated flags
- **WHEN** capture is called with properties `{"$active_feature_flags": ["custom"]}`
- **THEN** the event has `$active_feature_flags` equal to `["custom"]`

## MODIFIED Requirements

### Requirement: Server SDKs build every event in one layer order

A server SDK that delivers events through capture v1 SHALL build each event in this order, for every event type its public API produces (capture, AI capture, exception capture, identify or person-property events, alias and group identify). Steps 4 and 5 apply to every SDK on capture v1, client SDKs included; a client SDK builds steps 1 to 3 as **Caller-supplied event properties take precedence** describes:

1. **Identity resolves first.** The distinct id comes from the call, then the ambient request context, then a generated personless id (or the SDK's existing error for a missing id). A context session id becomes `$session_id` unless the event has its own.
2. **The call's own values.** The call's `properties` and `options`, and typed call values (`groups`, a typed `$set` or `$set_once`), which win key by key over the same key in `properties`. On an identify-style event this step also sets `process_person_profile` from the call alone: the call's option, else its `$process_person_profile` property moved into the option, else `true` unless step 1 generated a personless id (see **Distinct ids and identity fallbacks on capture v1**).
3. **Fill-only defaults**, each layer filling only what the layers above left unset: a built-in integration's library label (`$lib` with `$lib_version`, see **Events name their own library**), then the ambient request context, then the SDK-level default properties and options, then the values the SDK adds itself (`$is_server`, `$geoip_disable` from the client setting, system context, the `$feature/<key>` properties derived from a flags snapshot or `send_feature_flags`, `$release_id`, the `process_person_profile: false` option for a personless event, `$trace_id` with `$span_id` from an active OpenTelemetry span, added as a pair only when no layer set either key, and last the SDK's own `$lib` and `$lib_version`, filled as a pair by the rule in **Events name their own library**). A property is unset only when its key is missing, so a `null` property blocks the fill; an option is unset when it is missing or `null`. `$lib` and `$lib_version` merge key by key like other properties. An SDK MAY also treat a `$lib` or `$lib_version` that is not a non-empty string as unset while merging layers; the SDK's own pair fill always does. `$set`, `$set_once`, `$groups` and `$group_set` fill one level deep when both values are objects.
4. **`before_send`** runs on an isolated copy of the assembled event, including `options`, and has the final say. On an identify-style event whose option is set, the SDK removes any `$process_person_profile` property first, so the hook sees one value. The SDK SHALL NOT add or re-add any value after the hook, with two allowances: it MAY re-impose the uuid it generated before the hook, because a hook must not resend an SDK-generated uuid (see **Event uuid is sent in canonical form**), and it MAY treat a returned event whose `options` is absent as keeping the pre-hook options, while an empty `options` map still clears them. Where a minimized `$feature_flag_called` event is built, its allowlist SHALL be applied after step 3 and before step 4, and SHALL keep the legacy option properties, `$session_id` and `$window_id`.
5. **Hoisting**, once, in the wire builder: the legacy option properties move into `options`, `$session_id` and `$window_id` move to their top-level fields. `$lib` and `$lib_version` stay in `properties`.

In a wrapper whose events a native SDK delivers, the wrapper's hook runs first, then the native SDK adds its own values, then the native SDK's `before_send` runs and has the final say. The wrapper's hooks do not run on every event type (see `before-send-hook`).

A per-call argument such as `disable_geoip` belongs to step 2, so it beats a context or global `$geoip_disable`, while a `$geoip_disable` in the same call's `properties` still wins over it (see **Client-level GeoIP control with per-call override**); the client-level setting belongs to step 3, so a context or global value beats it. A built-in AI or MCP integration SHALL set `process_person_profile: false` at step 2 when it substitutes a trace or session id for a missing user id. Adding groups to an event SHALL NOT turn person processing on.

Legacy capture: posthog-python 7.x merged `super_properties` over the call's properties and posthog-go 1.x merged `DefaultEventProperties` over the call's properties; both reversed in their capture v1 majors.

#### Scenario: The call wins over context, global and SDK values (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the SDK-level default properties carry "plan" equal to "free" and "$is_server" equal to false
- **AND** the ambient request context, where the SDK has one, carries "plan" equal to "team"
- **WHEN** capture is called with distinct id "user-123", event "Signed Up", and properties:
  | property | value |
  | plan     | pro   |
- **AND** pending captures are flushed
- **THEN** the first received event property "plan" should equal JSON "pro"
- **AND** the first received event property "$is_server" should equal JSON false

#### Scenario: Lower layers fill only unset keys and a null property blocks the fill (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the SDK-level default properties carry "plan" equal to "free" and "region" equal to "eu"
- **WHEN** capture is called with JSON arguments:
  """application/json
  {"distinct_id":"user-123","event":"Signed Up","properties":{"plan":null}}
  """
- **AND** pending captures are flushed
- **THEN** the first received event property "plan" should be absent or equal JSON null
- **AND** the first received event property "region" should equal JSON "eu"

#### Scenario: A global option fills an unset option and a null option does not block it (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the SDK-level default options carry "cookieless_mode" equal to true
- **WHEN** capture is called with JSON arguments:
  """application/json
  {"distinct_id":"user-123","event":"Signed Up","options":{"cookieless_mode":null}}
  """
- **AND** pending captures are flushed
- **THEN** the first received event option "cookieless_mode" should equal JSON true

#### Scenario: Nested person and group properties fill one level deep (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the SDK-level default properties carry "$set" equal to JSON `{"tier":"gold","source":"default"}`
- **WHEN** capture is called with JSON arguments:
  """application/json
  {"distinct_id":"user-123","event":"Signed Up","properties":{"$set":{"source":"call"}}}
  """
- **AND** pending captures are flushed
- **THEN** the first received event property "$set" should equal JSON `{"tier":"gold","source":"call"}`

#### Scenario: before_send sees the filled event and can remove a default (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the SDK-level default properties carry "plan" equal to "free"
- **AND** before-send records the event it receives and deletes the property "$is_server"
- **WHEN** capture is called with distinct id "user-123" and event "Signed Up"
- **AND** pending captures are flushed
- **THEN** the event before-send received should have property "plan" equal to "free" and property "$is_server" equal to true
- **AND** the first received event property "$is_server" should be absent
- **AND** the first received event property "plan" should equal JSON "free"

#### Scenario: Groups never force person processing (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **WHEN** capture is called with JSON arguments:
  """application/json
  {"distinct_id":"user-123","event":"Signed Up","groups":{"company":"acme"}}
  """
- **AND** pending captures are flushed
- **THEN** the first received event property "$groups" should equal JSON `{"company":"acme"}`
- **AND** the first received event option "process_person_profile" should be absent

## REMOVED Requirements

### Requirement: Empty variant is not an active feature flag

**Reason**: SDKs no longer send `$active_feature_flags`, because PostHog does not store it. No flag list remains for an empty variant to stay out of.

**Migration**: Stop adding `$active_feature_flags` to events (see **Events omit the properties PostHog does not store**). A flag whose value is `""` keeps its `$feature/<key>` property with the value `""`, which the client scenario of **Events omit the properties PostHog does not store** checks.
