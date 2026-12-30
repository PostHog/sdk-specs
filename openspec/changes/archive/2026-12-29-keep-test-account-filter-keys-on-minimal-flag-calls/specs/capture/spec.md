## MODIFIED Requirements

### Requirement: Events omit the properties PostHog does not store

PostHog's event store drops the following top-level event properties when it writes an event. The SDK SHALL NOT add any of them to an event it builds, including `$feature_flag_called`, `$experiment_exposure` and a minimized `$feature_flag_called` event, whether the value comes from its flag cache, a flags snapshot, `send_feature_flags`, bootstrap data, persisted state, or a property the SDK registers itself.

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

The SDK MAY keep these values in memory or in persistent storage for its own use, such as payload reads and survey or tour display.

`$feature/<key>` is not on the list. Capture SHALL attach `$feature/<key>` wherever the other requirements call for it, including for a flag whose value is the empty string `""`. The event store keeps those values.

The SDK SHALL NOT remove a value that the caller supplies under one of these names, in a capture call's properties, a property the caller registers, or a `before_send` hook (see **Caller-supplied event properties take precedence**). A minimized `$feature_flag_called` event still strips a value from the call's properties or a registered property, because `feature-flag-called-tracker` strips those from a minimized event, unless the team's keep list names the property (see "Per-team keep list for minimal flag-called events" there). A value that a `before_send` hook adds stays, because the hook runs after the allowlist (see **Server SDKs build every event in one layer order**).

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
  | checkout  | blue  | {"cta":"Try now"} |
  | legacy-ui | ""    |                   |
- **WHEN** capture is called with event "Signed Up"
- **THEN** one event named "Signed Up" should be enqueued
- **AND** the enqueued event property "$feature/checkout" should equal "blue"
- **AND** the enqueued event property "$feature/legacy-ui" should equal ""
- **AND** the enqueued event should not include property "$active_feature_flags"
- **AND** the enqueued event should not include property "$feature_flag_payloads"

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
