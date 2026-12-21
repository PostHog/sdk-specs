## MODIFIED Requirements

### Requirement: AI event size and batching on capture v1

An SDK that delivers events through capture v1 and supports AI capture SHALL NOT send an AI event it measures over the 8 MiB ceiling on `properties`. With the default cap, it SHALL NOT refuse one at or under that size; a lowered cap MAY refuse a smaller event. The SDK SHALL measure the serialized `properties` of the event against the cap, as PostHog capture does. An event over the SDK's measure SHALL have its content properties removed on every send path, including immediate and synchronous ones, as **Oversized AI events are sent without their content** describes. An event still over the measure after that removal, or with none to remove, SHALL be dropped on every send path and reported through the SDK's error surface or a log line that names the event and its byte size (or "over N bytes" when the SDK stops measuring at the cap) and never its content.

The AI lane SHALL batch by bytes with a 5 MiB target, checked before appending: when the batch is non-empty and the next event would exceed the target, the batch is sent first and the event starts the next one, so order is kept and an event over the target ships alone.

Capture does not remove content. It drops an AI event over its own per-event cap with `details: ai_event_too_big` and one over the project's AI byte budget with `details: ai_byte_rate_limited`; the SDK SHALL surface both as opaque `details` strings like any other drop.

#### Scenario: An event at the ceiling is sent and one over it is dropped with a content-free log (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 2
- **WHEN** capture_ai is called with event "$ai_generation" named "at-ceiling" whose properties serialize to exactly 8388608 bytes
- **AND** capture_ai is called with event "$ai_generation" named "over-ceiling" whose properties serialize to 9437184 bytes, none of them content properties, and contain the marker "SECRET-MARKER"
- **AND** pending captures are flushed
- **THEN** the AI batch endpoint should receive exactly 1 event
- **AND** the received event should be "at-ceiling"
- **AND** the SDK should report "over-ceiling" as dropped or log its event name and byte size
- **AND** the log output should not contain "SECRET-MARKER"

#### Scenario: AI batches close before the byte target (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 10
- **WHEN** capture_ai is called sequentially 3 times with an event named "gen-{index}" whose properties serialize to about 3 MiB
- **AND** pending captures are flushed
- **THEN** at least 2 capture request should have been received on the AI batch endpoint
- **AND** no received request body should exceed the SDK's byte target plus envelope overhead
- **AND** the events "gen-0", "gen-1" and "gen-2" should all have been received, in any order across the requests

### Requirement: Oversized AI events are sent without their content

When an event sent through `capture_ai`, whatever its name, is over the SDK's per-event size cap (see **AI event size and batching on capture v1**), the SDK SHALL remove each of these content properties that the event has, `$ai_input`, `$ai_output`, `$ai_output_choices`, `$ai_input_state`, `$ai_output_state` and `$ai_tools`, then set `$ai_content_removal_reason` to `"event_too_large"` and `$ai_event_bytes_before_removal` to the serialized byte size of the event's `properties` before removal, which is the measure PostHog capture's per-event AI cap uses. An SDK that stops measuring at the cap SHALL still measure the full `properties` size before removing content. It sets both properties even when the caller supplied them. It SHALL then measure again: an event now under the cap is sent, and an event still over the cap, or with none of the six properties to remove, is dropped as **AI event size and batching on capture v1** describes and gets neither property. The analytics lane never removes content; `capture` keeps dropping an event over its cap.

Removing content is not a drop: the SDK SHALL NOT report the removal as a dropped event or a delivery failure, and where the AI method returns a value it returns the event's UUID. Later outcomes for the stripped event (a per-event drop such as `misrouted_event`, `ai_event_too_big` or `ai_byte_rate_limited`, or a transport failure) are reported like any other event's. Server SDKs SHALL log one warning that names the event and its byte sizes before and after removal, and never its content; client SDKs MAY log it only in debug mode, like their drop lines. Capture does not remove content on any v1 route: it drops an `$ai_*` event over the project's own per-event cap, so an event the SDK already stripped passes through as received, and PostHog ingestion raises an `ai_content_removed` ingestion warning for an `$ai_*` event whose `$ai_content_removal_reason` is `event_too_large`.

#### Scenario: oversized AI events are sent without their content (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON `{"$ai_model":"gpt"}`
- **AND** the SDK is flushed
- **THEN** one event named "$ai_generation" should be received on the AI batch endpoint
- **AND** its properties should not include "$ai_input"
- **AND** its properties should include "$ai_model" "gpt"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer above the per-event cap
- **AND** the SDK should log one warning naming the event and its byte sizes
- **AND** the SDK should not report the event as dropped
- **AND** the log output should not contain the event's property values

#### Scenario: capture_ai replaces caller-supplied removal properties on an oversized event (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON `{"$ai_content_removal_reason":"custom","$ai_event_bytes_before_removal":1}`
- **AND** the SDK is flushed
- **THEN** one event named "$ai_generation" should be received on the AI batch endpoint
- **AND** its properties should not include "$ai_input"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer above the per-event cap

#### Scenario: oversized AI events are sent without their content on immediate delivery (@server @requires:immediate_delivery)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the SDK supports immediate delivery
- **AND** capture_ai is configured for immediate delivery
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property larger than the per-event cap, and custom properties represented by JSON `{"$ai_model":"gpt"}`
- **AND** the immediate send completes
- **THEN** one event named "$ai_generation" should be received on the AI batch endpoint
- **AND** its properties should not include "$ai_input"
- **AND** its properties should include "$ai_model" "gpt"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer above the per-event cap
- **AND** the SDK should not report the event as dropped

#### Scenario: AI events still oversized without their content are dropped logging name and size only (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", an "$ai_input" property of a few bytes, and a custom property larger than the per-event cap
- **AND** the SDK is flushed
- **THEN** the AI batch endpoint should receive no events
- **AND** the SDK should report the drop or log the event name and byte size
- **AND** the log output should not contain the event's property values

#### Scenario: an oversized AI event with no content properties is dropped (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **WHEN** capture_ai is called with distinct id "user-123", event "$ai_generation", and a custom property larger than the per-event cap
- **AND** the SDK is flushed
- **THEN** the AI batch endpoint should receive no events
- **AND** the SDK should report the drop or log the event name and byte size
- **AND** the log output should not contain the event's property values
