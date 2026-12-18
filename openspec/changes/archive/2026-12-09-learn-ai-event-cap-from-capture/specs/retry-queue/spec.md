## MODIFIED Requirements

### Requirement: Capture v1 status classification and attempt budget

An SDK that delivers events through capture v1 SHALL retry a capture request only on HTTP `404`, `408`, `429`, `500`, `502`, `503` and `504`, on a network error or timeout before a response is read, and for the `retry` entries of a 2xx `results` map. `404` and `429` are retried like the server errors so that a transient status (a route still rolling out, an edge rate limit) does not drop data; after the last attempt the batch is reported with that status. Every other response SHALL be terminal for the request, including `400`, `401`, `402` (billing limit; no per-event results, so every event in the request is reported lost), `413` and `415`; the one exception is a `413` for an AI-lane request carrying exactly one event, which is a size refusal and triggers the one stripped resend that **Oversized AI events are sent without their content** in `capture-ai` describes. The SDK SHALL NOT fall back to a legacy endpoint on `404`, and a server SDK SHALL NOT split or halve the batch on `413` (client SDKs: see below). A 2xx whose body is not a readable `results` map is terminal.

On a server SDK, each batch SHALL get at most four attempts by default (three retries), with the retry count configurable within a bounded range. An AI event's size resend (see `capture-ai`, at most one per event) never counts against this budget or moves the backoff: an attempt that carries only size resends is sent at once, without a wait and without spending an attempt, even when retries are disabled or the budget is spent; an attempt that also carries `retry` events spends an attempt and waits as usual, because of those events. The waits before the second, third and fourth attempts SHALL be 100 ms, 200 ms and 400 ms (100 ms doubling), each multiplied by a random factor in `[0.75, 1.25]`, and never above a 30 second ceiling. A `Retry-After` header SHALL raise the wait to at least its value, clamped to the ceiling, and the jitter SHALL never shorten it. `Retry-After` SHALL be honored on a retryable status and on a 2xx with `retry` entries. Capture's own `408`, `500`, `503` and `504` responses, and a 2xx with `retry` entries, carry `Retry-After: 1`, so the SDK waits at least 1 second before resending after them. After the last attempt, every event still pending SHALL be reported as exhausted through the SDK's error surface. The SDK SHALL NOT keep the events for a later flush; the analytics and AI lanes of a capture v1 server SDK are in-memory queues, not durable queues. One exception: when the last attempt got no HTTP response (a network error or timeout), the SDK MAY put the events still pending back at the head of the lane's queue for the next flush instead of reporting them, keeping their uuids and timestamps and bounded by the queue cap. The next flush sends them in a new request with a new `PostHog-Request-Id`. posthog-node 6 does this. The exception never applies when the last attempt got an HTTP response.

A client SDK that delivers events through capture v1 keeps them in a durable disk queue instead. Such an SDK SHALL wait 1 second before the first resend, doubling to 30 seconds, with jitter, and MAY have no attempt limit, so it reports no event as exhausted; the queue's size cap evicts the oldest events. On a `413` for a batch of more than one event it MAY halve the batch and resend it; a `413` for a single event is terminal, except for an AI event's one size resend (see `capture-ai`). An attempt carrying only AI size resends is sent at once, without waiting or advancing the backoff; when `retry` events go with it, the SDK waits as usual because of those events. A `Retry-After` header SHALL raise the wait to at least its value after jitter, capped at 30 seconds.

Resends SHALL be SDK attempts, with the header rules in `capture`: the HTTP library's own retry mechanism SHALL be off for capture requests, because a library retry resends the stale `PostHog-Request-Timestamp` and attempt number.

Legacy capture: `429` was retried, several SDKs retried every `5xx`, and some shrank the batch on `413`.

#### Scenario: Retryable statuses are retried with doubling waits (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock serves these ordered analytics responses:
  | status   | body                                   |
  | <status> | {"error":"temporary"}                  |
  | <status> | {"error":"temporary"}                  |
  | 200      | {"results":{"*":{"result":"ok"}}}      |
- **WHEN** capture is called with distinct id "user-123" and event "Retry Me"
- **AND** pending captures are flushed
- **THEN** exactly 3 capture request should have been received
- **AND** the first inter-request delay should be at least 75 milliseconds and at most 125 milliseconds
- **AND** the second inter-request delay should be at least 150 milliseconds and at most 250 milliseconds
- **AND** all recorded request attempts should be consecutive integers starting at one
  Examples:
  | status |
  | 404    |
  | 429    |
  | 502    |

#### Scenario: Terminal statuses are not retried and are reported (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock serves these ordered analytics responses:
  | status   | body                                        |
  | <status> | {"error":"<error>"}                         |
  | 200      | {"results":{"*":{"result":"ok"}}}           |
- **WHEN** capture is called with distinct id "user-123" and event "Final"
- **AND** pending captures are flushed
- **AND** 2000 milliseconds elapse without a public SDK call
- **THEN** exactly 1 capture request should have been received
- **AND** the SDK should report the event "Final" as not delivered with status <status>
  Examples:
  | status | error                   |
  | 400    | request_parsing_error   |
  | 401    | invalid_api_token       |
  | 402    | billing_limit_exceeded  |
  | 413    | payload_too_large       |

#### Scenario: Retry-After raises the wait and jitter never lowers it (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock serves these ordered analytics responses:
  | status | headers           | body                                   |
  | 503    | Retry-After: 3    | {"error":"service_unavailable"}        |
  | 200    |                   | {"results":{"*":{"result":"ok"}}}      |
- **WHEN** capture is called with distinct id "user-123" and event "Wait"
- **AND** pending captures are flushed
- **THEN** exactly 2 capture request should have been received
- **AND** the first inter-request delay should be at least 3000 milliseconds

#### Scenario: Exhausted retries are reported after the last attempt (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1 and maximum retries 1
- **AND** the mock serves these ordered analytics responses:
  | status | body                                                          |
  | 200    | {"results":{"*":{"result":"retry","details":"not_persisted"}}} |
  | 200    | {"results":{"*":{"result":"retry","details":"not_persisted"}}} |
- **WHEN** capture is called with distinct id "user-123" and event "Never Stored"
- **AND** pending captures are flushed
- **THEN** exactly 2 capture request should have been received
- **AND** the SDK should report the event "Never Stored" as exhausted with details "not_persisted"
- **AND** a later flush should send no further request for "Never Stored"

#### Scenario: A size resend spends no retry and waits for no backoff (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush threshold 1 and capture max retries 1
- **AND** the mock serves these ordered AI responses:
  | status | body                                                                                                   |
  | 200    | {"results":{"<uuid 0>":{"result":"drop","details":"ai_event_too_big","limit":5000000,"size":6000000}}} |
  | 503    | {"error":"temporary"}                                                                                  |
  | 200    | {"results":{"<uuid 0>":{"result":"ok"}}}                                                               |
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property that carries most of the bytes, serializing to 6000000 bytes
- **AND** pending captures are flushed
- **THEN** exactly 3 requests should have been received on the AI batch endpoint, all carrying the same uuid
- **AND** the first inter-request delay should be less than 75 milliseconds
- **AND** the second inter-request delay should be at least 75 milliseconds and at most 125 milliseconds
- **AND** the SDK should not report the event as dropped or failed

#### Scenario: A size resend rides with retry events and their wait (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush threshold 2 and capture max retries 1
- **AND** the mock serves these ordered AI responses:
  | status | body                                                                                                                                       |
  | 200    | {"results":{"<uuid 0>":{"result":"drop","details":"ai_event_too_big","limit":5000000,"size":6000000},"<uuid 1>":{"result":"retry"}}} |
  | 200    | {"results":{"<uuid 0>":{"result":"ok"},"<uuid 1>":{"result":"retry"}}}                                                                 |
- **WHEN** capture_ai is called with event "$ai_generation" and an "$ai_input" property that carries most of the bytes, serializing to 6000000 bytes
- **AND** capture_ai is called with event "$ai_span"
- **AND** pending captures are flushed
- **THEN** exactly 2 requests should have been received on the AI batch endpoint, both carrying both uuids
- **AND** the first inter-request delay should be at least 75 milliseconds and at most 125 milliseconds
- **AND** the SDK should report "$ai_span" as exhausted
- **AND** the SDK should not report "$ai_generation" as dropped or failed
