## MODIFIED Requirements

### Requirement: Per-event results drive what is resent and what is reported

An SDK that delivers events through capture v1 SHALL read the `results` object of a 2xx response, keyed by the event `uuid` in canonical lowercase hyphenated form, and treat each entry as the verdict for that event:

- `ok` and `warning` mean the event was stored; the SDK SHALL NOT resend it or report it as a failure. `details` on an `ok` or `warning` entry (for example `person_processing_disabled`) is informational.
- `drop` means capture refused the event; the SDK SHALL NOT resend it, except that an AI-lane event refused with `details: ai_event_too_big` is resent once without its content (see **Oversized AI events are sent without their content** in `capture-ai`) and is not reported as dropped when that resend is accepted. Every other `drop` entry, and an `ai_event_too_big` entry that is not resent, SHALL be reported through the SDK's error surface with the `details` tag as an opaque string.
- `retry` means capture could not store the event this time; the SDK SHALL resend only the `retry` events, in their original relative order, as a new attempt of the same batch, and SHALL report an event still `retry` after the last attempt as exhausted.
- An entry whose `result` value the SDK does not recognize, and an event whose uuid is absent from `results`, SHALL be treated as delivered.
- A 2xx whose body is not JSON, or whose `results` is missing, `null` or not an object, cannot be read. It is a terminal failure of the whole batch: the SDK SHALL NOT resend the batch and SHALL report its events as lost through its error surface. `{"results": {}}` can be read, and every event in that batch counts as delivered.

A `results` entry MAY carry the optional integer fields `limit` and `size`, in bytes. Capture sets them on a `drop` entry whose `details` is `ai_event_too_big`: `limit` is the cap the event was measured against and `size` is the event's measured size (see **AI event size and batching on capture v1** in `capture-ai`). They never change the entry's `result`, are absent from other entries and from older responses, and carry no meaning on the analytics route. An SDK SHALL ignore any entry field it does not recognize, and SHALL NOT fail the response, drop an event or change its verdict because an entry carries a field it does not use.

The SDK SHALL NOT hard-code the set of `details` tags. When a `results` entry carries `duplicates_dropped: n`, the request repeated that uuid: the first event with that uuid in the request takes the entry's `result` and `details`, and the SDK SHALL report exactly the next `n` events with that uuid as `drop` with the reason `duplicate_event_uuid`, never retrying them. The SDK SHALL NOT guard, split, rewrite or deduplicate repeated uuids before sending.

When no error handler is registered, the SDK SHALL log one aggregate line per batch that lost events, carrying the count, the cause and the endpoint, and never event content. A client SDK, which has no error handler, MAY log that line only in debug mode, because it can repeat on every flush during an outage; in debug mode it SHALL log it. On a client SDK this line replaces per-event reporting, and its cause is the `details` tag or the status. A 2xx whose body cannot be read counts as lost in this line, on client SDKs too.

Legacy capture: a 2xx meant the whole request was accepted and there was no per-event verdict.

#### Scenario: Only retry verdicts are resent (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 3
- **AND** the mock serves these ordered analytics responses:
  | status | body                                                                                                                                    |
  | 200    | {"results":{"<uuid 0>":{"result":"ok"},"<uuid 1>":{"result":"drop","details":"event_name_too_long"},"<uuid 2>":{"result":"retry","details":"not_persisted"}}} |
  | 200    | {"results":{"<uuid 2>":{"result":"ok"}}}                                                                                                |
- **WHEN** capture is called sequentially 3 times with zero-based top-level index substitution:
  """application/json
  {"distinct_id":"user-123","event":"event-{index}"}
  """
- **AND** pending captures are flushed
- **THEN** at least 2 capture request should have been received
- **AND** the second request should retain first-response retry UUIDs and omit its terminal UUIDs
- **AND** the SDK should report event "event-1" as dropped with details "event_name_too_long"
- **AND** the SDK should not report event "event-0" or "event-2" as failed

#### Scenario: Duplicate copies are reported, not resent (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 3
- **AND** the mock serves these ordered analytics responses:
  | status | body                                                                 |
  | 200    | {"results":{"0199c3e8-4c7b-7e2e-9f21-2b6d5a1c9e04":{"result":"ok","duplicates_dropped":2}}} |
- **WHEN** capture is called sequentially 3 times with the same uuid "0199c3e8-4c7b-7e2e-9f21-2b6d5a1c9e04" and events "first", "second" and "third"
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** the first request should contain 3 events with uuid "0199c3e8-4c7b-7e2e-9f21-2b6d5a1c9e04"
- **AND** the SDK should report events "second" and "third" as dropped with details "duplicate_event_uuid"
- **AND** the SDK should not report event "first" as failed

#### Scenario: Unknown verdicts and absent uuids count as delivered (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 2
- **AND** the mock serves these ordered analytics responses:
  | status | body                                                   |
  | 200    | {"results":{"<uuid 0>":{"result":"accepted_later"}}}   |
- **WHEN** capture is called sequentially 2 times with zero-based top-level index substitution:
  """application/json
  {"distinct_id":"user-123","event":"event-{index}"}
  """
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** the SDK should not report any event as failed

#### Scenario: Unknown and optional entry fields are ignored (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 2
- **AND** the mock serves these ordered analytics responses:
  | status | body                                                                                                                              |
  | 200    | {"results":{"<uuid 0>":{"result":"ok","limit":12000000,"size":1000,"future_field":true},"<uuid 1>":{"result":"drop","details":"event_name_too_long","size":300}}} |
- **WHEN** capture is called sequentially 2 times with zero-based top-level index substitution:
  """application/json
  {"distinct_id":"user-123","event":"event-{index}"}
  """
- **AND** pending captures are flushed
- **THEN** exactly 1 capture request should have been received
- **AND** the SDK should report event "event-1" as dropped with details "event_name_too_long"
- **AND** the SDK should not report event "event-0" as failed

### Requirement: Capture v1 request headers

An SDK that delivers events through capture v1 SHALL send these headers on every capture request:

- `Authorization: Bearer <project token>`. The token is never placed in the body.
- `Content-Type: application/json`.
- `User-Agent`, equal to the `PostHog-Sdk-Info` value.
- `PostHog-Sdk-Info: <library>/<version>`, where `<library>` is the SDK's own canonical `$lib` name (for example `posthog-python`, `posthog-go`, `posthog-rs` or `posthog-node`) and `<version>` is the package version actually shipped. The header names the SDK that sent the request. Capture uses it to fill `$lib` and `$lib_version` only on an event that does not name its own library (see **Events name their own library**), so a built-in integration labels its own events through `$lib` rather than relabeling the client. A wrapper SDK whose events a native SDK delivers configures the native SDK with its own library name and version, as `$lib` did on legacy capture.
- `PostHog-Request-Id`: a UUID minted once per batch and kept across every retry of that batch.
- `PostHog-Attempt`: `1` on the first attempt, incremented by one on each retry of the same batch.
- `PostHog-Request-Timestamp`: the send time of this attempt as an RFC 3339 string with an explicit offset and at least three fractional-second digits (see **Timestamps on capture v1**), taken from the same clock as the event timestamps and stamped again on every attempt.
- `Content-Encoding` only when the body is compressed, with one of `gzip`, `deflate`, `br` or `zstd`.

Every header value SHALL be visible ASCII. The body's `created_at` SHALL be set once per batch and kept across retries. Capture uses `PostHog-Request-Timestamp` to correct for client clock skew, so a retry that resends a stale timestamp shifts every event in the request by the retry delay; the SDK SHALL NOT let an HTTP library retry a capture request on its behalf.

A retry SHALL resend exactly the events it retries (an AI event's one size resend is the only addition, see **Oversized AI events are sent without their content** in `capture-ai`): every event of a batch that failed as a whole with a retryable status or a network error, or only the `retry` events of a 2xx `results` map. Events captured after the batch was first sent SHALL NOT join the retry, even when they are queued before it goes out. The retry keeps the batch's `PostHog-Request-Id` and `created_at` and increments `PostHog-Attempt`. The newer events go in a later batch with a new `PostHog-Request-Id` and `PostHog-Attempt: 1`. A server SDK retries inside one send, so the set it resends only shrinks and new events cannot join it. Events a server SDK puts back on its queue after a last attempt with no HTTP response (see `retry-queue`) go out in a new batch. A client SDK with a durable disk queue keeps the retry identity (request ID, attempt number and `created_at`) in memory with the queue entries it retries. When one of those entries is no longer in the queue (capacity eviction or a clear removed it), after the app restarts, or when the SDK halves a batch after a `413`, the SDK SHALL build its next batch from the queue as usual, with a new `PostHog-Request-Id` and `PostHog-Attempt: 1`. A client SDK MAY also halve its batch size after a request for more than one event times out before its response was read, so that a batch too large to upload within the request timeout still gets through; it then builds its next batches from the queue as usual, each with a new `PostHog-Request-Id` and `PostHog-Attempt: 1`. posthog-react-native 5.0 does this on both lanes. Its analytics lane keeps the retry identity of a single event that timed out. Allowed variation: when other AI events are queued, its AI lane moves a single event that timed out behind them, so they are not held up, and later sends it in a new request with a new `PostHog-Request-Id` and `PostHog-Attempt: 1`. A client SDK that sends a fatal crash synchronously, because the process may exit before a retry, MAY drop the retry identity and send that crash in a batch built from the queue as usual, which can include the events it was retrying. Capture uses the request ID and attempt number only for its logs and metrics, so starting over costs nothing but the attempt count.

#### Scenario: The first attempt carries the required headers (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **WHEN** capture is called with distinct id "user-123" and event "Signed Up"
- **AND** pending captures are flushed
- **THEN** the first request should authenticate with bearer token "phc_test_key"
- **AND** the first request header "Content-Type" should start with "application/json"
- **AND** the first request header "PostHog-Sdk-Info" should match "<library>/<version>" for the SDK under test
- **AND** the first request header "User-Agent" should equal the "PostHog-Sdk-Info" header
- **AND** the first request header "PostHog-Request-Id" should be a valid UUID
- **AND** the first request header "PostHog-Attempt" should be integer 1
- **AND** the first request header "PostHog-Request-Timestamp" should be an RFC 3339 timestamp with an explicit offset and at least 3 fractional-second digits

#### Scenario: A retry keeps the request id and restamps the attempt and timestamp (@server)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 1
- **AND** the mock serves these ordered analytics responses:
  | status | body                                   |
  | 503    | {"error":"service_unavailable"}        |
  | 200    | {"results":{"*":{"result":"ok"}}}      |
- **WHEN** capture is called with distinct id "user-123" and event "Signed Up"
- **AND** pending captures are flushed
- **THEN** at least 2 capture request should have been received
- **AND** all recorded request IDs should equal the nonempty first request ID
- **AND** all recorded request attempts should be consecutive integers starting at one
- **AND** the first two request headers "PostHog-Request-Timestamp" should be nonempty and different
- **AND** the first two request bodies should have the same "created_at"

#### Scenario: Events captured during a retry wait go in their own request (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock serves these ordered analytics responses:
  | status | headers             |
  | 503    | {"Retry-After":"5"} |
  | 200    | {}                  |
  | 200    | {}                  |
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 10
- **WHEN** capture is called with distinct id "test_user" and event "first_event"
- **AND** pending captures are flushed
- **AND** 1000 milliseconds elapse without a public SDK call
- **AND** capture is called with distinct id "test_user" and event "new_event"
- **AND** pending captures are flushed
- **AND** 8000 milliseconds elapse without a public SDK call
- **THEN** the analytics capture requests should be, in order:
  | events          | posthog-attempt | posthog-request-id | created_at |
  | ["first_event"] | 1               | A                  | A          |
  | ["first_event"] | 2               | A                  | A          |
  | ["new_event"]   | 1               | B                  | B          |
- **AND** the present event "uuid" lists in requests zero and one should be identical

#### Scenario: Events captured during a per-event retry wait go in their own request (@both)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the mock PostHog server is reset
- **AND** the mock serves these ordered analytics responses:
  | status | headers             | event_results    |
  | 200    | {"Retry-After":"5"} | ["ok","retry"]   |
  | 200    | {}                  | null             |
  | 200    | {}                  | null             |
- **AND** the SDK is initialized with token "phc_test_key" and flush threshold 10
- **WHEN** capture is called with distinct id "test_user" and event "first_event_0"
- **AND** capture is called with distinct id "test_user" and event "first_event_1"
- **AND** pending captures are flushed
- **AND** 1000 milliseconds elapse without a public SDK call
- **AND** capture is called with distinct id "test_user" and event "new_event"
- **AND** pending captures are flushed
- **AND** 8000 milliseconds elapse without a public SDK call
- **THEN** the analytics capture requests should be, in order:
  | events                            | posthog-attempt | posthog-request-id | created_at |
  | ["first_event_0","first_event_1"] | 1               | A                  | A          |
  | ["first_event_1"]                 | 2               | A                  | A          |
  | ["new_event"]                     | 1               | B                  | B          |

#### Scenario: A retry whose events left the queue starts a new request (@client)
- **GIVEN** a client SDK with a durable disk queue whose request with id "R" and attempt 1 failed with HTTP 503
- **AND** capacity eviction removed one of that request's events from the queue
- **WHEN** the SDK sends its next capture request
- **THEN** that request has a `PostHog-Request-Id` other than "R"
- **AND** its `PostHog-Attempt` is 1
