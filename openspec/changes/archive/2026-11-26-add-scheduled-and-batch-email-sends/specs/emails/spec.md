## MODIFIED Requirements

### Requirement: Public surface

A server SDK SHALL expose transactional email on its client as `emails`, with three operations: `send`, which queues or schedules one email, `batch`, which sends one email from a transactional template to each of up to 100 recipients, and `get`, which reads the status of an email that `send` or `batch` queued. `send` SHALL take two forms on one call: the template form, which names a transactional template made in PostHog by its ID, and the code form, which carries content the caller's code rendered. An SDK MAY also offer a standalone emails client that does not capture events.

#### Scenario: The client exposes send, batch and get
- **GIVEN** a server SDK client created with a secret key
- **WHEN** the caller reads `emails` on the client
- **THEN** it offers `send`, `batch` and `get`

#### Scenario: One send takes either form
- **GIVEN** a server SDK client created with a secret key
- **WHEN** the caller reads `send`
- **THEN** it accepts a template ID, and it accepts a template key with a subject and content

## ADDED Requirements

### Requirement: Scheduled send request

`send` SHALL take an optional scheduled time, `scheduledAt` / `scheduled_at`, in either form, as the language's date-time or an ISO 8601 time with a UTC offset. The SDK SHALL round the time up to the next millisecond and send it in the body as `scheduled_at`, an RFC 3339 time in UTC with milliseconds. A scheduled code-form send SHALL take every field of the code form, `cc`, `bcc`, attachments, `sensitive`, `tracking` and the message category included, and SHALL upload its attachments as "Attachment upload" describes before it sends the email. A send without a scheduled time SHALL carry no `scheduled_at`. A time without a UTC offset, or one that isn't a real calendar time, such as `2026-02-30T09:00:00Z`, SHALL fail the argument check with `invalid_scheduled_at`, and SHALL NOT be normalized into another time. The SDK SHALL NOT refuse a time for being in the past or more than 7 days ahead: PostHog sends a passed time now, and refuses a time more than 7 days after the request with `400` and `scheduled_too_far`.

#### Scenario: A scheduled time rounds up to the next millisecond
- **WHEN** the caller sends an email with scheduled time `2026-11-20T09:00:00.000400Z`
- **THEN** the body has `"scheduled_at": "2026-11-20T09:00:00.001Z"`

#### Scenario: A time with an offset is sent in UTC
- **WHEN** the caller sends an email with scheduled time `2026-11-20T10:00:00+01:00`
- **THEN** the body has `"scheduled_at": "2026-11-20T09:00:00.000Z"`

#### Scenario: A code-form send takes a scheduled time
- **WHEN** the caller sends to `user@example.com` with template key `password-reset`, subject `Reset your password`, HTML `<p>Hi</p>` and scheduled time `2026-11-20T09:00:00Z`
- **THEN** the body is `{"template_key": "password-reset", "subject": "Reset your password", "html": "<p>Hi</p>", "to": "user@example.com", "scheduled_at": "2026-11-20T09:00:00.000Z"}`

#### Scenario: A time without an offset sends nothing
- **WHEN** the caller sends an email with scheduled time `2026-11-20T09:00:00`
- **THEN** the SDK reports the error code `invalid_scheduled_at`
- **AND** no request is made

#### Scenario: A date that doesn't exist sends nothing
- **WHEN** the caller sends an email with scheduled time `2026-02-30T09:00:00Z`
- **THEN** the SDK reports the error code `invalid_scheduled_at`
- **AND** no request is made

### Requirement: Scheduling only on PostHog Cloud

Only PostHog Cloud schedules emails. A PostHog that doesn't schedule would send the email at once, and no check of its answer can undo that. So a send with a scheduled time SHALL fail with `scheduling_requires_cloud`, naming the scheduled time field and without sending any request, the request for upload URLs included, unless the app host it sends to, after the rules of "App host", is exactly `https://us.posthog.com` or `https://eu.posthog.com`. A reverse proxy or custom domain in front of PostHog Cloud SHALL be refused too, and so SHALL an app host with credentials in it, such as `https://user:secret@us.posthog.com`, since it isn't exactly one of them. The error's message SHALL name only the host, never a credential in the app host URL. A client with no app host MAY report `missing_app_host` instead.

#### Scenario: A custom app host can't schedule
- **GIVEN** a client whose app host is `https://posthog.example.com`
- **WHEN** the caller sends an email with a scheduled time
- **THEN** the SDK reports the error code `scheduling_requires_cloud`
- **AND** no request is made

#### Scenario: A custom app host uploads no attachments for a scheduled send
- **GIVEN** a client whose app host is `https://posthog.example.com`
- **WHEN** the caller sends a code-form email with one attachment and a scheduled time
- **THEN** the SDK reports the error code `scheduling_requires_cloud`
- **AND** no upload request and no send request are made

#### Scenario: A Cloud app host with credentials can't schedule
- **GIVEN** a client whose app host is `https://user:secret@us.posthog.com`
- **WHEN** the caller sends an email with a scheduled time
- **THEN** the SDK reports the error code `scheduling_requires_cloud`
- **AND** no request is made
- **AND** no field of the error contains `secret`

#### Scenario: A Cloud ingestion host can schedule
- **GIVEN** a client whose host is `https://eu.i.posthog.com` and that sets no app host
- **WHEN** the caller sends an email with a scheduled time
- **THEN** the request goes to `https://eu.posthog.com/api/messaging/send/email/` with `scheduled_at`

#### Scenario: A send without a scheduled time skips the check
- **GIVEN** a client whose app host is `https://posthog.example.com`
- **WHEN** the caller sends an email without a scheduled time
- **THEN** the request goes to `https://posthog.example.com/api/messaging/send/email/`

### Requirement: Scheduled send confirmation

For a send with a scheduled time, a `2xx` with a message ID SHALL count as a success only when PostHog confirms the time. It confirms it when the response has `"status": "scheduled"` and a `scheduled_at` that is the sent time to the millisecond, compared as an instant and not as text. The result SHALL then carry that time and show that the email is scheduled. It also confirms it with `"status": "queued"` and `"scheduled_at": null` within the grace of "Grace window for a passed time". The result SHALL then carry no scheduled time and show that the email goes out now. A send without a scheduled time SHALL ignore both fields.

#### Scenario: A scheduled answer confirms the time
- **GIVEN** a send with scheduled time `2026-11-20T09:00:00.000Z`
- **WHEN** the response is `202` with `{"message_id": "msg_1", "status": "scheduled", "scheduled_at": "2026-11-20T09:00:00Z"}`
- **THEN** the result has ID `msg_1` and scheduled time `2026-11-20T09:00:00.000Z`

#### Scenario: A scheduled answer with another time is not a confirmation
- **GIVEN** a send with scheduled time `2026-11-20T09:00:00.000Z`
- **WHEN** the response is `202` with `{"message_id": "msg_1", "status": "scheduled", "scheduled_at": "2026-11-20T09:00:00.001Z"}`
- **THEN** the SDK reports the error code `schedule_not_confirmed`

### Requirement: Grace window for a passed time

PostHog answers `"status": "queued"` with `"scheduled_at": null` when the time had passed by its clock, and sends the email now. Because the two clocks can drift apart, the SDK SHALL accept that answer as an immediate send when the scheduled time, rounded up to the millisecond, is at most 60 seconds after the send's first attempt, by the client's clock. The first attempt is the moment the SDK sends the first request of the send to the send route; requests that upload attachments before it don't count. The SDK SHALL NOT measure the window from when the answer arrives or from a retry. A later time with that answer SHALL fail with `schedule_not_confirmed`.

#### Scenario: A slow answer doesn't stretch the window
- **GIVEN** a send whose scheduled time is 62 seconds after its first attempt
- **WHEN** the response arrives 3 seconds after the first attempt and is `202` with `{"message_id": "msg_1", "status": "queued", "scheduled_at": null}`
- **THEN** the SDK reports the error code `schedule_not_confirmed`
- **AND** never a success

#### Scenario: A retry doesn't shrink the window
- **GIVEN** a send whose scheduled time is 58 seconds after its first attempt
- **WHEN** the first attempt fails with a `503`, and the retry's response arrives 30 seconds after the first attempt and is `202` with `{"message_id": "msg_1", "status": "queued", "scheduled_at": null}`
- **THEN** the result has ID `msg_1` and shows that the email goes out now

#### Scenario: An upload doesn't start the window
- **GIVEN** a code-form send with one attachment and a controlled clock, whose upload takes 2 seconds before the first request to the send route
- **AND** a scheduled time 59 seconds after that first request to the send route, so 61 seconds after the upload started
- **WHEN** the response is `202` with `{"message_id": "msg_1", "status": "queued", "scheduled_at": null}`
- **THEN** the result has ID `msg_1` and shows that the email goes out now

#### Scenario: A retry doesn't restart the window
- **GIVEN** a send whose scheduled time is 62 seconds after its first attempt
- **WHEN** the first attempt fails with a `503`, and the retry starts 5 seconds after the first attempt and is answered `202` with `{"message_id": "msg_1", "status": "queued", "scheduled_at": null}`
- **THEN** the SDK reports the error code `schedule_not_confirmed`

### Requirement: Unconfirmed schedule

A `2xx` with a message ID that doesn't confirm the scheduled time SHALL produce the error `schedule_not_confirmed`, and SHALL NOT be retried. That includes a response with no `status` or no `scheduled_at`, as from a PostHog that ignored the time. The error SHALL carry the response's HTTP status, the scheduled time field, and the message ID, because PostHog accepted the email and it may go out at another time. Its fix SHALL say to read the email's status with `get` and that message ID before sending it again, and that a `404` from that read right after the send means PostHog hasn't recorded the email's first status yet, so read again a few seconds later. When the caller set the send's idempotency key, the fix SHALL say that any send of the email again uses the same key and the same request, within 24 hours of the first request that used the key, so it can't make a second email, and that after those 24 hours the caller reads the status instead, since PostHog's guarantee that a key makes no second email lasts only those 24 hours. When the SDK generated the send's key, the fix SHALL say not to send the email again, since any new send makes a second email. The fix SHALL NOT advise sending it with another idempotency key. The SDK SHALL still log the response's warnings.

#### Scenario: An acceptance that ignores the time is not a success
- **GIVEN** a send with a scheduled time
- **WHEN** the response is `202` with `{"message_id": "msg_1"}`
- **THEN** the SDK makes 1 attempt and reports the error code `schedule_not_confirmed` with status 202 and message ID `msg_1`

#### Scenario: An unconfirmed schedule with a generated key says not to send again
- **GIVEN** a send with a scheduled time and no idempotency key from the caller
- **WHEN** the response is `202` with `{"message_id": "0190f6d2-7c1e-7b3a-9f5e-1c2d3e4f5a6b"}`
- **THEN** the fix says to read the status of `0190f6d2-7c1e-7b3a-9f5e-1c2d3e4f5a6b` with `get`
- **AND** the fix says not to send the email again
- **AND** the fix doesn't advise sending it with another idempotency key

#### Scenario: An unconfirmed schedule says how to read it and send it again
- **GIVEN** a send with a scheduled time and the idempotency key `key_1` from the caller
- **WHEN** the response is `202` with `{"message_id": "0190f6d2-7c1e-7b3a-9f5e-1c2d3e4f5a6b"}`
- **THEN** the fix says to read the status of `0190f6d2-7c1e-7b3a-9f5e-1c2d3e4f5a6b` with `get` before sending it again
- **AND** the fix says that a `404` from that read right after the send means to read again a few seconds later
- **AND** the fix says that any send of it again uses `key_1` and the same request, within 24 hours of the first request that used `key_1`
- **AND** the fix doesn't advise sending it with another idempotency key

### Requirement: Scheduled delivery status

The status read SHALL pass through `scheduled`, the status of an email that waits for its scheduled time. An SDK that models statuses as a closed type SHALL have a member for `scheduled`, and SHALL still pass through statuses it doesn't know.

#### Scenario: A scheduled email reads as scheduled
- **WHEN** the response is `200` with a valid record whose status is `scheduled`
- **THEN** the record has status `scheduled`

### Requirement: Batch request

`batch` SHALL take a template ID, optional shared template data, a list of recipients, and an optional per-call maximum number of retries. Each recipient SHALL take `to`, and optionally a distinct ID, its own template data and an idempotency key. Each attempt SHALL send one request for every recipient, and a call SHALL NOT split its recipients across requests: `POST {app host}/api/messaging/send/email_batch/` with a JSON body holding `template_id` (in lowercase), `message_data` (the shared template data, or an empty object), and `recipients`, each with `to`, `idempotency_key`, and `distinct_id` and `message_data` only when the caller passed them. The request SHALL use the authentication and host rules of a send, SHALL carry `Content-Type: application/json`, `Accept: application/json` and the SDK's user agent, and SHALL carry no `Idempotency-Key` header. Each attempt SHALL wait at least 45 seconds for the answer, or the client's request timeout when that is longer. A batch SHALL NOT take a scheduled time.

#### Scenario: A batch is one request with a key per recipient
- **WHEN** the caller sends a batch with template ID `0190F6D2-7C1E-7B3A-9F5E-1C2D3E4F5A6B`, shared template data `{"plan": "pro"}`, and recipients `ada@example.com` with key `key_ada` and template data `{"name": "Ada"}`, and `bob@example.com` with no key
- **THEN** the SDK makes one request, `POST {app host}/api/messaging/send/email_batch/` with `Content-Type: application/json`, `Accept: application/json` and the SDK's user agent
- **AND** the request has no `Idempotency-Key` header
- **AND** the body is `{"template_id": "0190f6d2-7c1e-7b3a-9f5e-1c2d3e4f5a6b", "message_data": {"plan": "pro"}, "recipients": [{"to": "ada@example.com", "idempotency_key": "key_ada", "message_data": {"name": "Ada"}}, {"to": "bob@example.com", "idempotency_key": "<a UUID v4>"}]}`

### Requirement: Batch argument checks

Before any request, the SDK SHALL check the template ID, shared template data and retry limit as "Argument checks" checks a send, that the batch has 1 to 100 recipients, and each recipient as "Argument checks" checks a send. A recipient without an idempotency key SHALL get a UUID v4. Two recipients with the same key SHALL fail the check with `invalid_idempotency_key`. No recipients SHALL fail with `invalid_recipients`, and more than 100 SHALL fail with `invalid_recipients` and a fix that says to split them into batches of at most 100. A failed check SHALL send no request.

#### Scenario: More than 100 recipients sends nothing
- **WHEN** the caller sends a batch with 101 recipients
- **THEN** the SDK reports the error code `invalid_recipients` with a fix to split the recipients into batches of at most 100
- **AND** no request is made

#### Scenario: Two recipients with one key send nothing
- **WHEN** the caller sends a batch whose two recipients both have the idempotency key `key_1`
- **THEN** the SDK reports the error code `invalid_idempotency_key`
- **AND** no request is made

#### Scenario: A batch without recipients sends nothing
- **WHEN** the caller sends a batch with no recipients
- **THEN** the SDK reports the error code `invalid_recipients`
- **AND** no request is made

#### Scenario: A template ID that is not a UUID sends no batch
- **WHEN** the caller sends a batch with template ID `welcome` and one recipient, `ada@example.com`
- **THEN** the SDK reports an argument error that names the template ID
- **AND** no request is made

#### Scenario: Shared template data that isn't a mapping sends no batch
- **WHEN** the caller sends a batch with shared template data `[]` and one recipient, `ada@example.com`
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A negative retry limit sends no batch
- **WHEN** the caller sends a batch with a maximum of -1 retries and one recipient, `ada@example.com`
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A fractional retry limit sends no batch
- **WHEN** the caller sends a batch with a maximum of 0.5 retries and one recipient, `ada@example.com`, in an SDK whose retry limit can take a fraction
- **THEN** the SDK reports an argument error
- **AND** no request is made

### Requirement: Batch retries

The SDK SHALL retry a batch's request as "Retryable responses" and "Retry timing" retry a send, with the same body, so every recipient keeps its idempotency key on every attempt. Unlike a send, a batch SHALL send no retry once shutdown has started: a batch that waits to retry ends at once. A recipient that was Unconfirmed then stays Unconfirmed, and every other recipient fails with `client_closed`.

#### Scenario: A retry reuses each recipient's key
- **GIVEN** a batch of two recipients without idempotency keys
- **WHEN** the first attempt fails with a `503` and the retry is answered `200` with a result for each
- **THEN** both attempts send the same body, with the same `idempotency_key` for each recipient

#### Scenario: Shutdown keeps the results of an attempt in flight
- **GIVEN** a batch of two recipients whose request PostHog has received but not answered yet
- **WHEN** the caller shuts the client down
- **THEN** shutdown doesn't finish while PostHog hasn't answered
- **WHEN** PostHog then answers `200`, 1 second later and within any shutdown timeout the SDK has, with `{"results": [{"message_id": "m0", "status": "queued", "replayed": false}, {"message_id": "m1", "error": {"code": "recipient_suppressed", "detail": "Suppressed.", "status": 422, "retryable": false}}]}`
- **THEN** shutdown finishes
- **AND** the batch call returns the first recipient Queued with message ID `m0`
- **AND** the second recipient Failed with code `recipient_suppressed`
- **AND** no recipient fails with `client_closed`

#### Scenario: Shutdown that times out before PostHog answers keeps recipients Unconfirmed
- **GIVEN** a batch of two recipients whose request PostHog has received and never answers, in an SDK whose shutdown takes a timeout, and a controlled clock
- **WHEN** the caller shuts the client down with a timeout of 100 milliseconds
- **THEN** shutdown finishes within about 100 milliseconds
- **WHEN** the clock passes the attempt's timeout
- **THEN** the batch call ends, with no retry
- **AND** both recipients are Unconfirmed with their idempotency keys, and none fails with `client_closed`

#### Scenario: Shutdown keeps an uncertain answer of an attempt in flight Unconfirmed
- **GIVEN** a batch of two recipients whose request PostHog has received but not answered yet
- **WHEN** the caller shuts the client down, and PostHog then answers `503`
- **THEN** the SDK sends no retry
- **AND** both recipients are Unconfirmed, and none fails with `client_closed`

#### Scenario: Shutdown ends a batch's wait to retry at once
- **GIVEN** a batch of two recipients whose first attempt failed with a `503`, and a controlled clock that the test does not advance
- **WHEN** the caller shuts the client down while the batch waits to retry
- **THEN** the batch call ends before the clock advances
- **AND** the SDK sends no retry
- **AND** both recipients are Unconfirmed

#### Scenario: Shutdown after a lost answer and a refused retry keeps recipients Unconfirmed
- **GIVEN** a batch of two recipients whose first attempt failed with a `503` and whose retry was answered `429` with code `throttled`, and a controlled clock that the test does not advance
- **WHEN** the caller shuts the client down while the batch waits to retry again
- **THEN** the batch call ends before the clock advances, with no further retry
- **AND** both recipients are Unconfirmed with the `503` as their cause, and none fails with `client_closed`

#### Scenario: Shutdown after a refused attempt fails every recipient
- **GIVEN** a batch of two recipients whose first attempt was answered `429` with code `throttled`, and a controlled clock that the test does not advance
- **WHEN** the caller shuts the client down while the batch waits to retry
- **THEN** the batch call ends before the clock advances
- **AND** the SDK sends no retry
- **AND** both recipients are Failed with `client_closed`

### Requirement: Batch recipient results

A `2xx` with one result per recipient, in request order, SHALL settle each recipient as one of three statuses, whatever its success status: PostHog answers `200`. Each result SHALL carry the recipient's position, `to`, idempotency key, status, the message ID when PostHog named one as a string that isn't empty or only whitespace, and an error unless the recipient is Queued. Any other `message_id`, an empty or whitespace-only string included, SHALL be left out of the result.

- **Queued**: the result has `"status": "queued"`, a message ID that is a string that isn't empty or only whitespace, and no error. The result SHALL carry the message ID and `replayed`. A result with `"status": "queued"` and no error but without such a message ID leaves the recipient Unconfirmed. A result with an error follows the rules for its error, whatever its `status`.
- **Unconfirmed**: the result's error has code `delivery_unavailable` or `idempotency_key_in_flight`, or no code, or the result is neither Queued nor an error. A code that isn't a string, or is empty or only whitespace, counts as no code. PostHog may still send the email.
- **Failed**: the result's error has any other code, such as `recipient_suppressed`. The error SHALL carry that code, a message from `detail`, and the status from the result's error.

PostHog derives a recipient's message ID from its idempotency key, so the ID names the email PostHog keeps for that key, if any. When the key was also used for another email, that may be the other email, whatever the recipient's status: Queued means PostHog accepted the request, not that the ID is this recipient's email. When a result has `idempotency_key_reused`, whether the recipient is Failed or, after a lost answer, stays Unconfirmed, its error SHALL name that conflict whether or not the result has a message ID, and its fix SHALL NOT say to send it again with that key, since PostHog holds the key for another request. After a lost answer, in either outcome, its error and fix SHALL NOT advise sending it again with a new key either, even when PostHog's `detail` does, since the first attempt may still have queued it. A Failed recipient's error carries the code itself. When the result has a message ID, the error SHALL say that the ID belongs to an earlier request that used this key, not to this recipient's email, and SHALL NOT say whether that email went out: its status is for `get` to tell. When it has none, the error SHALL NOT name an ID.

When an earlier attempt of the same call got no usable answer, as in "Batch refusal after a lost answer", a result that would be Failed SHALL leave the recipient Unconfirmed instead, under "Unconfirmed recipient wording". Only a Queued result settles such a recipient, except that `idempotency_key_reused` MAY fail it, since sending it again with the same key can't succeed. A recipient that stays Unconfirmed keeps its first cause and its same-key advice, as "Unconfirmed recipient wording" says, except after `idempotency_key_reused`, as above.

A `2xx` without a result for each recipient SHALL produce the error `api_error`, leave every recipient Unconfirmed, and SHALL NOT be retried. The SDK SHALL log the response's warnings.

#### Scenario: A retry after a lost answer settles only the Queued recipients
- **GIVEN** a batch of two recipients
- **WHEN** the first attempt times out, and the retry is answered `200` with `{"results": [{"message_id": "m0", "status": "queued", "replayed": true}, {"message_id": "m1", "error": {"code": "recipient_unreachable", "detail": "Unreachable.", "status": 422, "retryable": false}}]}`
- **THEN** the first recipient is Queued with message ID `m0`
- **AND** only the second recipient is Unconfirmed
- **AND** the second recipient's error keeps the timeout as its cause, not `recipient_unreachable`, and its fix says to send it again with the same email and idempotency key

#### Scenario: A key conflict after a lost answer warns in either outcome
- **GIVEN** a batch of one recipient, `bob@example.com` with key `key_1`
- **WHEN** the first attempt times out, and the retry is answered `200` with `{"results": [{"message_id": "7d1c4a2e-5b3f-4e8a-9c6d-2f1e0a9b8c7d", "error": {"code": "idempotency_key_reused", "detail": "This Idempotency-Key was already used for a different request. Use a new key for a new email.", "status": 422, "retryable": false}}]}`
- **THEN** the recipient is either Failed with code `idempotency_key_reused`, or Unconfirmed with the timeout as its cause and an error that names the key conflict
- **AND** in either case its error says the message ID belongs to an earlier request that used this key, not to this recipient's email
- **AND** its fix doesn't say to send it again with `key_1`
- **AND** in either case, neither its error nor its fix says to send it again with a new key

#### Scenario: Each recipient gets its own outcome
- **GIVEN** a batch of three recipients
- **WHEN** the response is `200` with results `{"message_id": "m0", "status": "queued", "replayed": false}`, `{"message_id": "m1", "error": {"code": "recipient_suppressed", "detail": "Suppressed.", "status": 422, "retryable": false}}` and `{"message_id": "m2", "error": {"code": "delivery_unavailable", "detail": "Not confirmed.", "status": 503, "retryable": true}}`
- **THEN** the first recipient is Queued with message ID `m0`
- **AND** the second is Failed with code `recipient_suppressed` and message ID `m1`
- **AND** the third is Unconfirmed with message ID `m2`

#### Scenario: Another success status with a result per recipient settles them
- **GIVEN** a batch of two recipients
- **WHEN** the response is `201` with `{"results": [{"message_id": "m0", "status": "queued", "replayed": false}, {"message_id": "m1", "error": {"code": "recipient_suppressed", "detail": "Suppressed.", "status": 422, "retryable": false}}]}`
- **THEN** the first recipient is Queued with message ID `m0`
- **AND** the second is Failed with code `recipient_suppressed`

#### Scenario: An answer without a result per recipient leaves them unconfirmed
- **GIVEN** a batch of two recipients
- **WHEN** the response is `200` with `{"results": [{"message_id": "m0", "status": "queued"}]}`
- **THEN** the SDK makes 1 attempt and reports the error code `api_error`
- **AND** both recipients are Unconfirmed

#### Scenario: A key conflict's message ID names the earlier email
- **GIVEN** a batch of one recipient, `bob@example.com` with key `key_1`, after an earlier send to `ada@example.com` with key `key_1`
- **WHEN** the response is `200` with `{"results": [{"message_id": "7d1c4a2e-5b3f-4e8a-9c6d-2f1e0a9b8c7d", "error": {"code": "idempotency_key_reused", "detail": "This key was already used.", "status": 422, "retryable": false}}]}`
- **THEN** the recipient is Failed with code `idempotency_key_reused`
- **AND** its error says the message ID `7d1c4a2e-5b3f-4e8a-9c6d-2f1e0a9b8c7d` belongs to an earlier request that used this key, not to this recipient's email
- **AND** its error doesn't say whether that email was sent

#### Scenario: A key conflict without a message ID keeps its code
- **GIVEN** a batch of one recipient
- **WHEN** the response is `200` with `{"results": [{"error": {"code": "idempotency_key_reused", "detail": "This key was already used.", "status": 422, "retryable": false}}]}`
- **THEN** the recipient is Failed with code `idempotency_key_reused`
- **AND** its result and error name no message ID

#### Scenario: A key conflict with a message ID that isn't a string names no ID
- **GIVEN** a batch of one recipient
- **WHEN** the response is `200` with `{"results": [{"message_id": 42, "error": {"code": "idempotency_key_reused", "detail": "This key was already used.", "status": 422, "retryable": false}}]}`
- **THEN** the recipient is Failed with code `idempotency_key_reused`
- **AND** its result and error name no message ID

#### Scenario: A queued result with an empty message ID is not Queued
- **GIVEN** a batch of one recipient
- **WHEN** the response is `200` with `{"results": [{"message_id": "", "status": "queued"}]}`
- **THEN** the recipient is Unconfirmed
- **AND** its result has no message ID

#### Scenario: A queued result without a string message ID is not Queued
- **GIVEN** a batch of one recipient
- **WHEN** the response is `200` with `{"results": [{"message_id": 42, "status": "queued"}]}`
- **THEN** the recipient is Unconfirmed
- **AND** its result has no message ID

#### Scenario: A queued result with a whitespace-only message ID is not Queued
- **GIVEN** a batch of one recipient
- **WHEN** the response is `200` with `{"results": [{"message_id": "   ", "status": "queued", "replayed": false}]}`
- **THEN** the recipient is Unconfirmed
- **AND** its result has no message ID

#### Scenario: A recipient error with a whitespace-only code is Unconfirmed
- **GIVEN** a batch of one recipient
- **WHEN** the response is `200` with `{"results": [{"message_id": "m0", "error": {"code": "  ", "detail": "Not confirmed.", "status": 503, "retryable": true}}]}`
- **THEN** the recipient is Unconfirmed with message ID `m0`, not Failed

#### Scenario: A recipient error with a code that isn't a string is Unconfirmed
- **GIVEN** a batch of one recipient
- **WHEN** the response is `200` with `{"results": [{"message_id": "m0", "error": {"code": 503, "detail": "Not confirmed.", "status": 503, "retryable": true}}]}`
- **THEN** the recipient is Unconfirmed with message ID `m0`, not Failed

### Requirement: Batch refusals

When the batch fails as a whole, the SDK SHALL report the error through "Error channel", and the error SHALL carry every recipient's result once the request was sent. Which recipients fail and which stay Unconfirmed SHALL follow the Batch errors table of this spec. In particular:

- A failure before the request, such as a failed argument check, `missing_secret_key`, `missing_app_host`, `client_disabled` or `client_closed`, SHALL send nothing and fail every recipient.
- A `409` with `batch_unavailable` SHALL fail every recipient: PostHog sent nothing. Its error SHALL say that batch sends aren't available for the project, and its fix SHALL say to send each recipient on its own with `send`, with the same template, `to`, distinct ID and idempotency key, and the recipient's template data merged over the shared data at the top level, which is the email the batch would have sent.
- A `409` with any other code, or with no code, SHALL leave every recipient Unconfirmed, with their keys and the same-key advice of "Unconfirmed recipient wording". Only `batch_unavailable` says that a `409` sent nothing.
- A network error, a timeout or a `5xx`, once the retries are spent, SHALL leave every recipient Unconfirmed.

When the call fails with any recipient Unconfirmed, the error of the call SHALL NOT say that the emails weren't sent or weren't queued, and SHALL NOT advise new idempotency keys, even when the response's `detail`, `why` or `fix` says so. For such text this rule overrides "Error fields": the SDK SHALL leave it out or replace it. It SHALL say that PostHog didn't confirm them, so they may still go out, and its fix SHALL say to send each Unconfirmed recipient again with the same email and idempotency key, within 24 hours of the first request that used it.

#### Scenario: batch_unavailable fails every recipient
- **GIVEN** a batch of two recipients
- **WHEN** the response is `409` with code `batch_unavailable`
- **THEN** the SDK makes 1 attempt and reports the error code `batch_unavailable` with name `application_error`
- **AND** both recipients are Failed
- **AND** the fix says to send each recipient on its own with `send`, with the same template, `to`, distinct ID and idempotency key, and its template data merged over the shared data at the top level

#### Scenario: Another 409 leaves every recipient unconfirmed
- **GIVEN** a batch of two recipients and a maximum of 0 retries
- **WHEN** the response is `409` with code `conflict`
- **THEN** the SDK reports the error code `conflict`
- **AND** both recipients are Unconfirmed, each with its idempotency key and advice to send it again with the same key

#### Scenario: A 409 without a code leaves every recipient unconfirmed
- **GIVEN** a batch of two recipients and a maximum of 0 retries
- **WHEN** the response is `409` with a body that isn't JSON
- **THEN** the SDK reports the error code `api_error`
- **AND** both recipients are Unconfirmed

#### Scenario: The error of a call with Unconfirmed recipients never says they weren't sent
- **GIVEN** a batch of two recipients and a maximum of 0 retries
- **WHEN** the response is `409` with `{"detail": "No emails were sent.", "why": "No emails were sent.", "fix": "Send them again with new idempotency keys."}` and no code
- **THEN** both recipients are Unconfirmed
- **AND** the error of the call says PostHog didn't confirm the emails, so they may still go out
- **AND** no field of the error, `why` included, says the emails weren't sent or weren't queued
- **AND** its fix says to send each recipient again with the same email and idempotency key, and never with new keys

#### Scenario: A failed check before the request fails every recipient
- **GIVEN** a client created without a secret key
- **WHEN** the caller sends a batch of two recipients
- **THEN** the SDK reports the error code `missing_secret_key`
- **AND** no request is made
- **AND** no recipient is Queued or Unconfirmed

### Requirement: Batch 404 without a field

PostHog answers an unknown template, batch sends that are off for the project, and a server without the batch route with the same `404`. So a `404` that names no field and whose code is `not_found`, `api_error`, blank or missing SHALL fail every recipient: PostHog sent nothing. The error SHALL keep code `not_found` and status 404. Its message SHALL say that PostHog found no template with this ID, or batch sends aren't available for this project, so it sent no email of this request. Its fix SHALL say to check the template ID and, if it is right, to send each recipient on its own with `send` until batch sends are available. The fix SHALL say to send each as "Batch refusals" says for `batch_unavailable`. The error SHALL NOT advise updating PostHog or say that batch sends are unavailable on this server, and the SDK SHALL NOT key on PostHog's `detail` text.

#### Scenario: A 404 without a field names both causes
- **GIVEN** a batch of two recipients
- **WHEN** the response is `404` with `{"code": "not_found", "detail": "Not found.", "attr": null}`
- **THEN** the SDK makes 1 attempt and reports the error code `not_found` with status 404
- **AND** both recipients are Failed
- **AND** the message says PostHog found no template with this ID, or batch sends aren't available for this project, so it sent no email of this request
- **AND** the fix says to check the template ID, and otherwise to send each recipient on its own

### Requirement: Batch content too large

A `413` SHALL fail every recipient with PostHog's code, or `content_too_large` when the response has none or its code isn't a string or is empty or only whitespace, and a fix that says to split the recipients into smaller batches: the request is more than PostHog takes at once. When the batch has one recipient, the fix MAY say to make the email smaller instead, such as its template data, since one recipient can't be split. A `400` with code `content_too_large` SHALL fail every recipient without that advice: the content or data sent to every recipient is over PostHog's limit for a batch, so splitting doesn't help, and the error SHALL keep PostHog's message and fix.

#### Scenario: A 413 says to split the batch
- **GIVEN** a batch of two recipients
- **WHEN** the response is `413` with code `content_too_large`
- **THEN** the SDK reports the error code `content_too_large` with status 413 and a fix to split the recipients into smaller batches
- **AND** both recipients are Failed

#### Scenario: A 413 without a code still says to split the batch
- **GIVEN** a batch of two recipients
- **WHEN** the response is `413` with a body that isn't JSON
- **THEN** the SDK reports the error code `content_too_large` with a fix to split the recipients into smaller batches

#### Scenario: A 413 with a whitespace-only code still says to split the batch
- **GIVEN** a batch of two recipients
- **WHEN** the response is `413` with `{"code": " ", "detail": "Too large."}`
- **THEN** the SDK reports the error code `content_too_large` with status 413 and a fix to split the recipients into smaller batches
- **AND** both recipients are Failed

#### Scenario: A 413 with a code that isn't a string still says to split the batch
- **GIVEN** a batch of two recipients
- **WHEN** the response is `413` with `{"code": 413, "detail": "Too large."}`
- **THEN** the SDK reports the error code `content_too_large` with status 413 and a fix to split the recipients into smaller batches
- **AND** both recipients are Failed

#### Scenario: A 413 for one recipient may say to make the email smaller
- **GIVEN** a batch of one recipient
- **WHEN** the response is `413` with code `content_too_large`
- **THEN** the SDK reports the error code `content_too_large` with status 413
- **AND** its fix says to split the recipients into smaller batches, or to make the email smaller
- **AND** the recipient is Failed

#### Scenario: A 400 content_too_large doesn't say to split the batch
- **GIVEN** a batch of two recipients
- **WHEN** the response is `400` with `{"code": "content_too_large", "detail": "The content or message_data that a batch sends to every recipient can be at most 256 KiB. Send larger emails one at a time."}`
- **THEN** the SDK reports the error code `content_too_large` with status 400 and PostHog's message
- **AND** the error doesn't say to split the recipients
- **AND** both recipients are Failed

### Requirement: Batch refusal after a lost answer

When an earlier attempt of the same call got no usable answer, such as a network error, a timeout, a `5xx`, or a `409` that left recipients Unconfirmed, that attempt may have queued every email. A refusal of a later attempt, such as a `400`, a `404`, a `409` with `batch_unavailable` or a `413` with `content_too_large`, SHALL then leave every recipient Unconfirmed. Its error SHALL NOT say that PostHog sent nothing, and SHALL NOT advise splitting the batch or sending with new keys. Its message SHALL say that some emails may have gone out, and its fix SHALL say to send each recipient again with the same email and idempotency key, within 24 hours of the first request that used it, and to read each recipient's result. After a refusal that says batch sends aren't available, `batch_unavailable` or a `404` that names no field and whose code is `not_found`, `api_error`, blank or missing, as "Batch 404 without a field" defines it, the fix SHALL say to send each recipient with `send` as "Batch refusals" says, since another batch would be refused too. After such a `404`, the fix SHALL first say to check the template ID, since the template may be gone, as "Batch 404 without a field" says. The error of the call SHALL carry this advice, not only the recipients' results, and every field of it, `detail` and `why` included, SHALL agree with that fix: for such text this rule overrides "Error fields", and the SDK SHALL leave out or replace any that says PostHog sent nothing or advises another route, such as sending the batch again.

#### Scenario: A refused retry after a lost answer never says nothing was sent
- **GIVEN** a batch of two recipients
- **WHEN** the first attempt times out, and the retry is answered `404` with `{"code": "not_found", "detail": "No email was sent. Send the batch again.", "why": "Send the batch again once the template exists.", "attr": null}`
- **THEN** the SDK reports the error code `not_found`
- **AND** both recipients are Unconfirmed
- **AND** the message says some emails may have gone out, and never that nothing was sent
- **AND** the fix says to check the template ID first
- **AND** the fix says to then send each recipient with `send`, with the same idempotency key, and doesn't say to send the batch again
- **AND** each recipient's fix says the same, the template check first
- **AND** no field of the call's error, `detail` and `why` included, says to send the batch again or that no email was sent
- **AND** the call's error doesn't carry PostHog's `detail` or `why` text

#### Scenario: batch_unavailable on a retry after a lost answer
- **GIVEN** a batch with shared template data `{"plan": "pro", "user": {"name": "there", "tier": "free"}}` and two recipients, one with template data `{"user": {"name": "Ada"}}`
- **WHEN** the first attempt fails with a `503`, and the retry is answered `409` with code `batch_unavailable`
- **THEN** both recipients are Unconfirmed
- **AND** the error says some emails may have gone out
- **AND** the fix says to send each recipient with `send`, with the same template, `to`, distinct ID and idempotency key, and its template data merged over the shared data at the top level, such as `{"plan": "pro", "user": {"name": "Ada"}}`, where the recipient's `user` replaces the shared one whole
- **AND** the fix doesn't say to send the batch again
- **AND** each recipient's fix says to send it with `send` and the same idempotency key, with its template data merged over the shared data at the top level, and never to send the batch again
- **AND** each recipient's error keeps the `503`'s code and status as its cause

### Requirement: Unconfirmed recipient wording

An Unconfirmed recipient's error SHALL say that PostHog didn't confirm the email and that it may still go out, and its fix SHALL say to send that recipient again with the same email and idempotency key, within 24 hours of the first request that used it, so it can't make a second email. It SHALL NOT say that the email wasn't queued, wasn't sent or failed. Every field of its error, `detail` and `why` included, SHALL agree with its fix: for such text this rule overrides "Error fields", and the SDK SHALL leave out or replace any that says the email wasn't sent, or advises a new key or another route than its fix. When a later answer refuses a recipient that is already Unconfirmed, the SDK SHALL keep the recipient's first cause as its error, and MAY keep the later answer in a separate field. A later `idempotency_key_reused` MAY fail the recipient instead, since sending it again with the same key can't succeed. When the recipient stays Unconfirmed instead, its error SHALL also name the key conflict, and its fix SHALL follow "Batch recipient results" instead of the same-key advice above. After a later refusal that says batch sends aren't available, as in "Batch refusal after a lost answer", each Unconfirmed recipient's fix SHALL match the fix of the call, the template check after a `404` included: send it with `send`, with the same email and idempotency key, not with another batch. Its error SHALL keep its first cause's code and status, and SHALL NOT keep advice from that cause that conflicts with this fix, such as sending the batch again.

#### Scenario: An unconfirmed recipient is never told its email wasn't queued
- **GIVEN** a batch of one recipient
- **WHEN** the first attempt fails on the network, and the retry is answered `200` with `{"results": [{"message_id": "m0", "error": {"code": "recipient_unreachable", "detail": "PostHog can't reach this address, so this email wasn't sent.", "status": 422, "retryable": false}}]}`
- **THEN** the recipient is Unconfirmed
- **AND** its error says PostHog didn't confirm the email and it may still go out
- **AND** its error doesn't say the email wasn't sent

#### Scenario: No field of an Unconfirmed recipient's error contradicts its fix
- **GIVEN** a batch of two recipients and a maximum of 0 retries
- **WHEN** the response is `503` with `{"code": "delivery_unavailable", "detail": "These emails weren't sent.", "why": "Send them again with new idempotency keys."}`
- **THEN** both recipients are Unconfirmed, each with code `delivery_unavailable` and status 503
- **AND** no field of either recipient's error, `detail` and `why` included, says its email wasn't sent or advises a new key
- **AND** each recipient's fix says to send it again with the same email and idempotency key
