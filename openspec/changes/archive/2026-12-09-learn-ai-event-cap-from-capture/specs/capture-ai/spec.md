## MODIFIED Requirements

### Requirement: AI lane configuration is scoped to the AI lane

An SDK that delivers events through capture v1 and supports AI capture SHALL expose the AI lane's compression mode, queue capacity and request timeout as public options named after the lane (for example `capture_ai_compression`, `capture_ai_max_queue_size` and `capture_ai_timeout` in posthog-python; `CaptureAICompression`, `CaptureAIMaxQueueSize` and `CaptureAIBatchUploadTimeout` in posthog-go; `capture_ai_compression` and `capture_ai_max_queue_size` in posthog-rs, whose request timeout is shared; `captureAiCompression`, `captureAiMaxQueueSize` and `captureAiRequestTimeoutMs` in posthog-node). The defaults SHALL be a queue capacity of 1000 events and a request timeout of 30 seconds on server SDKs. Client SDKs MAY use a smaller default queue, an idle read and write timeout instead of a deadline for the whole request, and a fixed disk cap that drops the oldest events. The default compression is the SDK's choice and SHALL be documented: posthog-python, posthog-go and posthog-rs default to none; posthog-node to gzip. The SDK SHALL offer only the codecs its runtime provides and SHALL validate the effective lane values after defaults are applied.

The analytics lane's compression and queue capacity, including environment variables that set analytics compression, SHALL NOT change AI uploads, and the reverse. Batching settings such as the flush threshold, flush interval and batch size, and the request timeout where the SDK has one shared value, MAY be shared between the lanes. The 5 MiB batch target SHALL NOT be configurable. The per-event size cap MAY be exposed (`capture_ai_max_event_bytes` in posthog-python; `captureAiMaxEventBytes` in posthog-node, posthog-react-native, posthog-ios, posthog-android and posthog-flutter; `CaptureAIMaxEventBytes` in posthog-go; the builder's own name in posthog-rs). It means "the largest AI event I want to send; PostHog may lower it", not a promise that events of that size are accepted. An SDK that exposes it SHALL accept an integer from 1 to 48000000 bytes. A value of 0 or below SHALL NOT become the cap, because a cap that small would drop every AI event: the SDK refuses it or treats it as unset, following its convention for its other lane options (posthog-python raises; posthog-go treats 0 as unset and refuses a negative value; the other SDKs treat it as unset). A value above 48000000 SHALL NOT take effect: the SDK refuses it or clamps it to 48000000 with a log. When the option is unset the starting cap is 12000000 bytes. How the option and the cap PostHog reports combine is defined by **The AI per-event cap follows the project's cap reported by capture**. The cap measures what the SDK's size check measures (see **AI event size and batching on capture v1**): where that is the whole serialized event, the SDK adds its envelope headroom (64 KiB in posthog-go, posthog-ios, posthog-android and the posthog-flutter desktop lane) to the cap.

#### Scenario: Analytics compression does not reach the AI lane (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush threshold 1, and analytics compression "gzip"
- **AND** no AI lane compression is configured
- **WHEN** capture is called with distinct id "test_user" and event "button_clicked"
- **AND** capture_ai is called with distinct id "test_user" and event "$ai_generation"
- **AND** pending captures are flushed
- **THEN** the request received on the analytics batch endpoint should declare "Content-Encoding" "gzip"
- **AND** the request received on the AI batch endpoint should carry the SDK's documented AI compression default

#### Scenario: A configured per-event cap below the project's cap lowers the limit (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK exposes a per-event size cap for the AI lane
- **AND** the AI batch endpoint answers every request with the header "PostHog-Max-Event-Bytes" "12000000"
- **WHEN** the SDK is initialized with a per-event cap of 2000000 bytes
- **AND** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 3000000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should not be received on the AI batch endpoint
- **AND** the SDK should report the event as dropped locally

#### Scenario: A per-event cap outside 1 to 48000000 does not take effect (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK exposes a per-event size cap for the AI lane
- **WHEN** the SDK is initialized with a per-event cap of 48000001 bytes, or of 0
- **THEN** the SDK should refuse the value, treat 0 as unset, or clamp 48000001 to 48000000 with a log
- **AND** the SDK should not use a cap outside 1 to 48000000 bytes

### Requirement: AI event size and batching on capture v1

An SDK that delivers events through capture v1 and supports AI capture SHALL measure each AI event against its effective AI per-event limit and SHALL NOT send one it measures over that limit. The effective limit starts at 12000000 bytes (or the option, where set) and follows the cap PostHog reports, as **The AI per-event cap follows the project's cap reported by capture** defines; no cap PostHog reports or the option sets exceeds 48000000 bytes. The SDK SHALL measure the serialized `properties` of the event, as PostHog capture does; an SDK that measures the whole serialized event instead SHALL compare it against the effective limit plus its 64 KiB envelope headroom. An event over the SDK's measure SHALL have its content properties removed on every send path, including immediate and synchronous ones, as **Oversized AI events are sent without their content** describes. An event still over the measure after that removal, or with none to remove, SHALL be dropped on every send path and reported through the SDK's error surface or a log line that names the event and its byte size (or "over N bytes" when the SDK stops measuring at the cap) and never its content.

The AI lane SHALL batch by bytes with a 5 MiB target, checked before appending: when the batch is non-empty and the next event would exceed the target, the batch is sent first and the event starts the next one, so order is kept and an event over the target ships alone.

Capture does not remove content. It drops an AI event over its own per-event cap with `details: ai_event_too_big` and the entry's `limit` and `size` and one over the project's AI byte budget with `details: ai_byte_rate_limited`; the SDK SHALL surface both as opaque `details` strings like any other drop.

#### Scenario: An event at the starting cap is sent and one over it is dropped with a content-free log (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 2
- **WHEN** capture_ai is called with event "$ai_generation" named "at-cap" whose properties serialize to exactly 12000000 bytes
- **AND** capture_ai is called with event "$ai_generation" named "over-cap" whose properties serialize to 13000000 bytes, none of them content properties, and contain the marker "SECRET-MARKER"
- **AND** pending captures are flushed
- **THEN** the AI batch endpoint should receive exactly 1 event
- **AND** the received event should be "at-cap"
- **AND** the SDK should report "over-cap" as dropped or log its event name and byte size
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

When an event sent through `capture_ai`, whatever its name, is over the SDK's effective per-event limit (see **AI event size and batching on capture v1**), or is refused for size by capture or by the edge proxy (see below), the SDK SHALL remove each of these content properties that the event has, `$ai_input`, `$ai_output`, `$ai_output_choices`, `$ai_input_state`, `$ai_output_state` and `$ai_tools`, then set `$ai_content_removal_reason` to `"event_too_large"` and `$ai_event_bytes_before_removal` to the serialized byte size of the event's `properties` before removal, which is the measure PostHog capture's per-event AI cap uses. An SDK that stops measuring at the cap SHALL still measure the full `properties` size before removing content. It sets both properties even when the caller supplied them. It SHALL then measure again: an event now under the cap is sent, and an event still over the cap, or with none of the six properties to remove, is dropped as **AI event size and batching on capture v1** describes and gets neither property. The analytics lane never removes content; `capture` keeps dropping an event over its cap.

A size refusal is either a 2xx `results` entry with `result: "drop"` and `details: "ai_event_too_big"`, or a 413 for a request that carried exactly one AI event. When the refused event still has at least one of the six content properties and the SDK has not already resent it for size, the SDK SHALL remove the content as above and, when the stripped event is within the effective limit, send it again with the same uuid. `$ai_event_bytes_before_removal` is the SDK's own measure of the event's `properties` before removal. The resend rides the next attempt of the same batch, alongside any `retry` events, and SHALL be sent even when retries are disabled or the batch's attempt budget is spent; each event gets at most one size resend, so no event gets more than one size resend. `retry` events that have spent the batch's attempt budget are not resent and are reported as exhausted as usual: the extra attempt past the budget carries only stripped size resends and needs no backoff wait. Within the budget, the resend rides the next attempt with the `retry` events and follows the batch's usual wait. A stripped resend that is refused again, a refused event with no content property to remove, and a refused event still over the effective limit after removal (which the refusal's `limit` may just have lowered) are not resent: each is reported as the refusal received, `ai_event_too_big` for a 2xx drop entry or status `413` for a 413, not as a local size drop. A 413 for a request with more than one event keeps its existing handling, and a bare 413 teaches no cap. Client SDKs with a disk queue rewrite the queued event in place when they strip it.

Removing content is not a drop: the SDK SHALL NOT report the removal, or the delivery of the stripped resend, as a dropped event, a delivery failure or an error callback, and where the AI method returns a value it returns the event's UUID. Later outcomes for the stripped event (a per-event drop such as `misrouted_event`, `ai_event_too_big` or `ai_byte_rate_limited`, or a transport failure) are reported like any other event's. Server SDKs SHALL log one warning that names the event and its byte sizes before and after removal, and never its content; client SDKs MAY log it only in debug mode, like their drop lines. Capture does not remove content on any v1 route: it drops an `$ai_*` event over the project's own per-event cap, so an event the SDK already stripped passes through as received, and PostHog ingestion raises an `ai_content_removed` ingestion warning for an `$ai_*` event whose `$ai_content_removal_reason` is `event_too_large`.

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

#### Scenario: an event refused for size by capture is resent once without its content (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves these ordered AI responses:
  | status | body                                                                                                         |
  | 200    | {"results":{"<uuid 0>":{"result":"drop","details":"ai_event_too_big","limit":5000000,"size":6000000}}} |
  | 200    | {"results":{"<uuid 0>":{"result":"ok"}}}                                                                     |
- **WHEN** capture_ai is called with event "$ai_generation", an "$ai_input" property that carries most of the bytes and custom properties represented by JSON `{"$ai_model":"gpt"}`, serializing to 6000000 bytes
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint, both carrying the same uuid
- **AND** the second request's event should not include "$ai_input"
- **AND** its properties should include "$ai_model" "gpt"
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"
- **AND** its "$ai_event_bytes_before_removal" should be an integer
- **AND** the SDK should not report the event as dropped or failed
- **AND** the SDK should not call the error callback

#### Scenario: a stripped resend refused again is dropped, with no third send (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves AI responses that answer every request with a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property that carries most of the bytes, serializing to 6000000 bytes
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint, both carrying the same uuid
- **AND** the SDK should report the event as dropped with details "ai_event_too_big"

#### Scenario: a refused event with no content properties is dropped without a resend (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves one AI response with a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000
- **WHEN** capture_ai is called with event "$ai_generation" and a custom property that makes the event 6000000 bytes, with none of the six content properties
- **AND** the SDK is flushed
- **THEN** exactly 1 request should have been received on the AI batch endpoint
- **AND** the SDK should report the event as dropped with details "ai_event_too_big"

#### Scenario: a 413 for a single-event request is resent once without content (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token"
- **AND** the mock serves these ordered AI responses: a bare 413 without PostHog headers, then a 200 with "ok" for the event
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint, both carrying the same uuid
- **AND** the second request's event should not include "$ai_input"
- **AND** the SDK should not report the event as failed

#### Scenario: a 413 for a multi-event request keeps its existing handling (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token" and flush threshold 2
- **AND** the mock serves a bare 413 for the first AI request
- **WHEN** capture_ai is called twice with events carrying an "$ai_input" property
- **AND** the SDK is flushed
- **THEN** exactly 1 request should have been received on the AI batch endpoint
- **AND** the SDK should report both events as not delivered with status 413
- **AND** no resend with content removed should be made because of the 413

#### Scenario: the size resend is sent even when retries are disabled (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK is initialized with token "test-token" and retries disabled
- **AND** the mock serves a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000, then an "ok" entry
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property that carries most of the bytes, serializing to 6000000 bytes
- **AND** the SDK is flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint
- **AND** the SDK should not report the event as dropped or failed

## ADDED Requirements

### Requirement: The AI per-event cap follows the project's cap reported by capture

Capture sends the header `PostHog-Max-Event-Bytes`, whose value is a decimal integer number of bytes, on every response it writes for the AI route once it has identified the project, whatever the status (2xx and error statuses alike); it omits the header when the project's cap is disabled. The value is the cap capture enforces for the token. An SDK that delivers events through capture v1 and supports AI capture SHALL keep one learned cap per AI lane, unset at start, and SHALL feed it from the header of every response from the AI endpoint whatever its status, and from the `limit` of every `ai_event_too_big` entry (see **Per-event results drive what is resent and what is reported** in `capture`), through one function. The header name is read case-insensitively. A value that is not a decimal integer from 1000000 to 48000000 (for example `""`, `"12MB"`, `"-1"`, `"0"`, `"999999"`, `"48000001"` or `"1e7"`) SHALL be ignored: the previous learned value, or the starting value, stays. The floor of 1000000 bytes applies only to learned values, because a tiny reported cap would stop every AI request with nothing able to correct it; the option keeps its range of 1 to 48000000. A valid value replaces the learned cap, raising or lowering it. A response without the header changes nothing and SHALL NOT be read as "no limit". Reading the header never changes how the response itself is handled: an error status is handled exactly as before. An SDK is not required to read the header on the analytics route, which does not carry it.

The effective limit is the starting cap of 12000000 bytes, or the option where set, while no cap is learned; once a cap is learned it is the smaller of the option (where set) and the learned cap. The SDK SHALL apply the effective limit wherever it sizes AI events, and where it sizes them only at capture time it SHALL also apply it when a batch is built, so that a cap learned while events are queued covers them. An event already stripped stays stripped.

When the option is set and a newly learned cap is below it, the SDK SHALL log one warning per client that names both numbers (for example "captureAiMaxEventBytes is 48000000 bytes but this project's cap is 12000000; larger AI events lose their content") and never event content.

Client SDKs SHALL persist the learned cap with their other state, keyed by the project token, so that a relaunch starts from it, reading a persisted value through the same check as a reported one, so a value that is not an integer from 1000000 to 48000000 is ignored; `reset()` keeps it, since it belongs to the project and not the user; a client configured with a different token SHALL NOT use it. Server SDKs keep it in memory.

#### Scenario: A reported cap above the starting cap raises the limit (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and no per-event cap option
- **AND** the AI batch endpoint answers with the header "PostHog-Max-Event-Bytes" "13000000"
- **WHEN** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 12500000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should be received on the AI batch endpoint with its properties intact

#### Scenario: A reported cap below the starting cap lowers the limit (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** the AI batch endpoint answers with the header "PostHog-Max-Event-Bytes" "5000000"
- **WHEN** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 6000000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should not be received on the AI batch endpoint
- **AND** the SDK should report the event as dropped locally

#### Scenario: A header on an error response updates the cap and the error is handled as before (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** the AI batch endpoint answers its first request with status <status> and the header "PostHog-Max-Event-Bytes" "5000000"
- **WHEN** capture_ai is called with an event whose properties serialize to 100 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event whose properties, none of them content properties, serialize to 6000000 bytes
- **AND** pending captures are flushed
- **THEN** the first request should have been handled exactly as a <status> response without the header is
- **AND** the later event should not be received on the AI batch endpoint

  Examples:
  | status |
  | 400    |
  | 402    |
  | 503    |

#### Scenario: A malformed header is ignored (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** the SDK has learned the cap 13000000 from a response
- **WHEN** the AI batch endpoint answers a request with the header "PostHog-Max-Event-Bytes" "<value>"
- **THEN** the SDK's effective limit should still be 13000000

  Examples:
  | value    |
  |          |
  | 12MB     |
  | -1       |
  | 0        |
  | 999999   |
  | 48000001 |
  | 1e7      |

#### Scenario: A cap learned from an entry's limit applies to later events (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and no per-event cap option
- **AND** the AI batch endpoint answers its first request with a "drop" entry with details "ai_event_too_big", "limit" 5000000 and "size" 6000000, and no "PostHog-Max-Event-Bytes" header
- **WHEN** capture_ai is called with an event whose properties, none of them content properties, serialize to 6000000 bytes
- **AND** pending captures are flushed
- **AND** capture_ai is called with an event "later" whose properties, none of them content properties, serialize to 5500000 bytes
- **AND** pending captures are flushed
- **THEN** the event "later" should not be received on the AI batch endpoint
- **AND** the SDK should report the event as dropped locally

#### Scenario: A response without the header keeps the learned cap (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK has learned the cap 5000000 from a response
- **WHEN** the AI batch endpoint answers a request without the header "PostHog-Max-Event-Bytes"
- **THEN** the SDK's effective limit should still be 5000000

#### Scenario: A queued event is sized against a newly learned cap (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK is initialized with token "phc_test_key"
- **AND** capture_ai has queued an event "big" with content properties serializing to 6000000 bytes
- **WHEN** a response carrying the header "PostHog-Max-Event-Bytes" "5000000" is received
- **AND** the next batch is built
- **THEN** the event "big" should be sent without its content properties
- **AND** its properties should include "$ai_content_removal_reason" "event_too_large"

#### Scenario: The option wins over a larger learned cap (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK is initialized with a per-event cap of 2000000 bytes
- **WHEN** the SDK learns the cap 12000000 from a response
- **THEN** the SDK's effective limit should be 2000000
- **AND** the SDK should log no warning

#### Scenario: An option above the starting cap is used until a lower cap is learned, with one warning (@server)
- **GIVEN** an isolated SDK with empty persistent storage
- **AND** the SDK is initialized with a per-event cap of 30000000 bytes
- **WHEN** capture_ai is called with an event "big" whose properties, none of them content properties, serialize to 20000000 bytes
- **AND** pending captures are flushed
- **THEN** the event "big" should be received on the AI batch endpoint with its properties intact
- **WHEN** the SDK learns the cap 12000000 from a response, and later learns it again from a second response
- **THEN** the SDK's effective limit should be 12000000
- **AND** the SDK should log exactly one warning naming 30000000 and 12000000
- **AND** the warning should not contain event content

#### Scenario: A learned cap is persisted per project token (@client)
- **GIVEN** an isolated client SDK with empty persistent storage
- **AND** the SDK is initialized with token "phc_token_a" and has learned the cap 5000000 from a response
- **WHEN** the SDK is relaunched with token "phc_token_a"
- **THEN** its effective limit should be 5000000
- **WHEN** the SDK is relaunched with token "phc_token_b"
- **THEN** its effective limit should be the starting cap 12000000
