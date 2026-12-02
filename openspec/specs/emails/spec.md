# Emails Specification

## Purpose

Send one email, such as a password reset, a receipt or, from code, a newsletter in a marketing message category, to one recipient — from a transactional template in PostHog, or from content the caller's code rendered — and read the email's delivery status by its message ID. Every attempt of one call uses the same idempotency key so PostHog can deduplicate retries, and an error keeps PostHog's stable code.

## Applicability

Server SDKs only. Both operations need a secret key (a project secret API key), which must never reach a client. The reference surfaces are `posthog.emails` in posthog-node and `client.emails`, `Emails` and `AsyncEmails` in posthog-python's `posthog.emails`. Other SDKs can use native names, async conventions, and error channels, as the requirements allow.

Not covered: local templates (template data on a code send, the content hash, the upload by key), and managing message categories and recipients' opt-outs outside a send. A later change specifies local templates.

## Public surface

Names below use posthog-node spelling, then posthog-python spelling.

| Operation | Inputs and defaults | Result |
|---|---|---|
| `send`, template form | Required `to`, `templateId` / `template_id`; optional `templateData` / `template_data`, `distinctId` / `distinct_id`, `idempotencyKey` / `idempotency_key` (default: a UUID v4 for the call), `maxRetries` (default: the client's) | Send result: `id`, `replayed`, `warnings` |
| `send`, code form | Required `to`, `templateKey` / `template_key`, `subject`, and `html`, `text` or both; optional `from` / `from_`, `replyTo` / `reply_to`, `cc`, `bcc`, `attachments`, `sensitive`, `tracking`, `captureEngagement` / `capture_engagement` (deprecated), `headers`, `tags`, `category` (default: none sent), plus the same `distinctId`, `idempotencyKey` and `maxRetries` | Send result: `id`, `replayed`, `warnings` |
| `get` | Message ID from a send result | Status record: `id`, `status`, `createdAt` / `created_at`, `statusAt` / `status_at`, `reason` |

| Client option | posthog-node | posthog-python | Default |
|---|---|---|---|
| Secret key | `secretKey` | `secret_key` | none |
| App host | `appHost` | `app_host` | derived from a PostHog Cloud host |
| Request timeout | `emailRequestTimeoutMs` | `email_request_timeout_seconds` | 15 seconds |
| Maximum retries | `emailRequestMaxRetries` | `email_request_max_retries` | 2 |
| Migrated from | `migratedFrom` | `migrated_from` | none |

## HTTP mapping

| Operation | Request | Success |
|---|---|---|
| `send`, template form | `POST {app host}/api/messaging/send/email/` with `{"template_id", "to", "message_data", "distinct_id"}` | `2xx` with `{"message_id", "replayed", "warnings"}` |
| `send`, code form | the same route, with `{"template_key", "subject", "html" and/or "text", "to", "capture_engagement", "from", "reply_to", "cc", "bcc", "sensitive", "tracking", "headers", "tags", "attachments", "distinct_id", "category"}` | `2xx` with `{"message_id", "replayed", "warnings"}` |
| Upload URLs for attachments, before a send | `POST {app host}/api/messaging/attachments/uploads/` with `{"files": [{"sha256", "size"}]}` | `2xx` with `{"files": [{"sha256", "status", "url", "method", "headers"}]}` |
| Upload of one file | `{method} {url}` (`PUT` today) with the answer's `headers` and the file's bytes, to PostHog's file storage | `2xx` |
| `get` | `GET {app host}/api/messaging/emails/{message_id}/` | `200` with `{"id", "status", "created_at", "status_at", "reason"}` |

These routes take the project from the secret key, so the path names no project. They accept project secret API keys only. The upload of a file goes to the storage URL that PostHog signed, without the secret key.

The status is one of `queued`, `sent`, `failed`, `delivered`, `bounced`, or `complained` today, and new statuses can appear.

## Error names

| Response | Name |
|---|---|
| `missing_secret_key`, or `401` | `missing_api_key` |
| `400` | `validation_error` |
| `403` | `invalid_permission` |
| `404` | `not_found` |
| `409` with `template_outdated` | `validation_error` |
| Other `409` | `concurrent_idempotent_requests` |
| `422` with `idempotency_key_reused` | `invalid_idempotent_request` |
| Other `422` | `validation_error` |
| `429` with `quota_limited` | `monthly_quota_exceeded` |
| Other `429`, such as `upload_quota_exceeded` | `rate_limit_exceeded` |
| `503`, or a network error | `service_unavailable` |
| `attachment_upload_failed` with a storage `429` | `rate_limit_exceeded` |
| `attachment_upload_failed` with a storage `5xx` | `service_unavailable` |
| `attachment_upload_failed` with a redirect, or another storage `4xx` | `application_error` |
| A local `invalid_*`, `too_many_attachments` or `message_too_large` error, with no HTTP status | `validation_error` |
| Another SDK error with no HTTP status, such as `client_disabled`, `client_closed`, `missing_app_host` or `unexpected_error` | `application_error` |
| Anything else | `application_error` |

## Requirements

### Requirement: Public surface

A server SDK SHALL expose transactional email on its client as `emails`, with two operations: `send`, which queues one email, and `get`, which reads the status of an email that `send` queued. `send` SHALL take two forms on one call: the template form, which names a transactional template made in PostHog by its ID, and the code form, which carries content the caller's code rendered. An SDK MAY also offer a standalone emails client that does not capture events.

#### Scenario: The client exposes send and get
- **GIVEN** a server SDK client created with a secret key
- **WHEN** the caller reads `emails` on the client
- **THEN** it offers `send` and `get`

#### Scenario: One send takes either form
- **GIVEN** a server SDK client created with a secret key
- **WHEN** the caller reads `send`
- **THEN** it accepts a template ID, and it accepts a template key with a subject and content

### Requirement: Email options

The client SHALL take an optional app host, a per-request timeout with a default of 15 seconds, and a maximum number of retries with a default of 2. `send` SHALL take a per-send maximum number of retries that overrides the client's for that call.

#### Scenario: Defaults apply when the client sets no email options
- **GIVEN** a client created with a secret key and no email options
- **WHEN** the caller sends an email and every attempt fails with a `503`
- **THEN** the SDK makes 3 attempts in total

#### Scenario: A per-send retry limit overrides the client's
- **GIVEN** a client whose maximum number of retries is 2
- **WHEN** the caller sends an email with a per-send maximum of 0 and the first attempt fails with a `503`
- **THEN** the SDK makes 1 attempt and reports the error

### Requirement: Secret key

The SDK SHALL authenticate every email request with the client's trimmed secret key, sent as `Authorization: Bearer <key>`. A client without a secret key SHALL report the error `missing_secret_key` without sending a request. The SDK SHALL never put the secret key or the request body in an error message or a log line.

#### Scenario: A client without a secret key sends nothing
- **GIVEN** a client created without a secret key
- **WHEN** the caller sends an email
- **THEN** the SDK reports the error code `missing_secret_key`
- **AND** no request is made

### Requirement: Migration header

The client SHALL take an optional migrated-from option naming the email provider the caller moved from. When it is set, the SDK SHALL add `X-PostHog-Migrated-From` with that value to every email request, both sends and status reads. When it is not set, the SDK SHALL NOT send the header.

#### Scenario: The migration header rides every email request
- **GIVEN** a client whose migrated-from option is `resend`
- **WHEN** the caller sends an email and then reads its status
- **THEN** both requests carry `X-PostHog-Migrated-From: resend`

### Requirement: App host

The SDK SHALL send email requests to the PostHog app host, not the ingestion host. A caller-set app host SHALL win, except that a PostHog Cloud host maps to its region's app host. Without one, `us.i.posthog.com`, `us.posthog.com` and `app.posthog.com` SHALL map to `https://us.posthog.com`, and `eu.i.posthog.com` and `eu.posthog.com` SHALL map to `https://eu.posthog.com`.

#### Scenario: An ingestion host maps to its region's app host
- **GIVEN** a client whose host is `https://eu.i.posthog.com` and that sets no app host
- **WHEN** the caller sends an email
- **THEN** the request goes to `https://eu.posthog.com/api/messaging/send/email/`

### Requirement: Custom host refusal

For a client host that is not PostHog Cloud and no caller-set app host, the SDK SHALL report the error `missing_app_host` without sending a request. A custom host is often an ingestion proxy, which must not receive the secret key.

#### Scenario: A custom host without an app host is refused
- **GIVEN** a client whose host is `https://proxy.example.com` and that sets no app host
- **WHEN** the caller sends an email
- **THEN** the SDK reports the error code `missing_app_host`
- **AND** no request is made

### Requirement: Send request

`send` SHALL send `POST {app host}/api/messaging/send/email/` with a flat JSON body whose fields follow the form the caller chose. The path SHALL NOT name a project; PostHog takes the project from the secret key.

The template form SHALL hold `template_id` (the template ID in lowercase), `to`, `message_data` (the template data, or an empty object), and `distinct_id` only when the caller passed a distinct ID.

The code form SHALL hold `template_key`, `subject`, `to`, and `html`, `text` or both. It SHALL hold `capture_engagement`, `from`, `reply_to`, `cc`, `bcc`, `sensitive`, `tracking`, `headers`, `tags`, `attachments`, `distinct_id` and `category` only when the caller passed them. A reply-to, cc or bcc given as one address SHALL be sent as a one-item list. An empty reply-to, cc, bcc or attachments list, and an empty or unset headers or tags mapping, SHALL be left out of the body. `attachments` SHALL hold the references that "Attachment upload" describes, not the files' bytes.

#### Scenario: The template and its data reach the send route
- **WHEN** the caller sends to `user@example.com` with template ID `0190F6D2-7C1E-7B3A-9F5E-1C2D3E4F5A6B`, template data `{"name": "Ada"}` and distinct ID `user_123`
- **THEN** the request is `POST {app host}/api/messaging/send/email/`
- **AND** the body is `{"template_id": "0190f6d2-7c1e-7b3a-9f5e-1c2d3e4f5a6b", "to": "user@example.com", "message_data": {"name": "Ada"}, "distinct_id": "user_123"}`

#### Scenario: Rendered content reaches the same send route
- **WHEN** the caller sends to `user@example.com` with template key `password-reset`, subject `Reset your password`, HTML `<p>Hi</p>` and distinct ID `user_123`
- **THEN** the body is `{"template_key": "password-reset", "subject": "Reset your password", "html": "<p>Hi</p>", "to": "user@example.com", "distinct_id": "user_123"}`

#### Scenario: One reply-to address is sent as a list
- **WHEN** the caller sends a code-form email with reply-to `support@example.com`
- **THEN** the body holds `"reply_to": ["support@example.com"]`

#### Scenario: An empty reply-to list is left out
- **WHEN** the caller sends a code-form email with an empty reply-to list
- **THEN** the body has no `reply_to`

#### Scenario: One cc address is sent as a list
- **WHEN** the caller sends a code-form email with cc `finance@example.com`
- **THEN** the body holds `"cc": ["finance@example.com"]`

#### Scenario: An empty bcc list is left out
- **WHEN** the caller sends a code-form email with an empty bcc list
- **THEN** the body has no `bcc`

#### Scenario: Sensitive and tracking reach the body as given
- **WHEN** the caller sends a code-form email with sensitive `true` and tracking `{"clicks": true}`
- **THEN** the body holds `"sensitive": true` and `"tracking": {"clicks": true}`

#### Scenario: Unset sensitive and tracking are left out
- **WHEN** the caller sends a code-form email without sensitive or tracking
- **THEN** the body has no `sensitive` and no `tracking`

#### Scenario: Empty headers are left out
- **WHEN** the caller sends a code-form email with headers `{}`
- **THEN** the body has no `headers`

#### Scenario: Headers reach the body as given
- **WHEN** the caller sends a code-form email with headers `{"X-Entity-Ref-ID": "order-1234"}`
- **THEN** the body holds `"headers": {"X-Entity-Ref-ID": "order-1234"}`

#### Scenario: Tags reach the body as given
- **WHEN** the caller sends a code-form email with tags `{"plan": "pro", "flow": "order-shipped"}`
- **THEN** the body holds `"tags": {"plan": "pro", "flow": "order-shipped"}`

### Requirement: Send request headers

A send SHALL carry `Content-Type: application/json`, `Accept: application/json`, the `Idempotency-Key`, and the SDK's user agent. The SDK SHALL NOT take the distinct ID from a request context.

#### Scenario: A send without a distinct ID ignores the request context
- **GIVEN** a request context whose distinct ID is `context_user`
- **WHEN** the caller sends an email without a distinct ID
- **THEN** the body has no `distinct_id`

### Requirement: Send code form

The code form SHALL take a required template key and subject, with `html`, `text` or both, and SHALL take an optional sender address, an optional reply-to of one address or a list of addresses, an optional capture-engagement flag, deprecated in favor of the `tracking` option, which PostHog treats as on when left out, optional email headers, a mapping of header names to string values that PostHog puts on the email itself, not on the HTTP request, and optional tags, a mapping of tag names to string values that PostHog adds to the email's events, and an optional message category, as "Send message category" says. The template key names the email so PostHog can group its metrics, logs and status under it; it is not a template stored in PostHog. PostHog sends the content as given and does not store it.

The code form SHALL also take optional `cc` and `bcc`, each one address or a list of addresses that get a copy, a hidden one for `bcc`; optional attachments, as "Attachments" describes; an optional `sensitive` flag, which marks an email that carries login links, reset tokens or codes; and an optional `tracking` setting: `true` to turn on opens, clicks and engagement events, `false` to turn off all tracking, or a mapping that turns `opens`, `clicks` and `engagement` on or off one by one. Left out, PostHog chooses the defaults for `sensitive` and `tracking`. An SDK whose language types these fields MAY take `cc` and `bcc` as a list only.

The SDK SHALL check only that headers and tags are each a mapping, and SHALL send them as given. PostHog decides which header names, tag names and values a send takes, and refuses the rest, so the SDK SHALL NOT check them.

PostHog refuses a send that sets both `capture_engagement` and `tracking`. The SDK SHALL send both as given when the caller sets both, and SHALL report PostHog's refusal as it reports any other.

The shared send inputs (the recipient, the distinct ID, the idempotency key and the per-send retry limit) apply to both forms.

One call SHALL carry exactly one form. The SDK SHALL refuse, before any request, a call that names neither form, a call that names both, and a call that sets a field belonging to the other form, such as template data on a code send or a subject on a template send. Capture engagement, `cc`, `bcc`, attachments, `sensitive`, `tracking` and the message category belong to the code form only: a template made in PostHog sets its own recipients, files and tracking, follows the project's engagement setting, and sends in its own category. An SDK whose types already keep a field off the template form refuses it through its types.

#### Scenario: An unset capture engagement is left out
- **WHEN** the caller sends a code-form email without a capture-engagement value
- **THEN** the body has no `capture_engagement`

#### Scenario: Capture engagement and tracking are sent together as given
- **WHEN** the caller sends a code-form email with capture engagement `false` and tracking `false`
- **THEN** the SDK makes the request
- **AND** the body holds `"capture_engagement": false` and `"tracking": false`

#### Scenario: A call that names both forms sends nothing
- **WHEN** the caller sends an email with both a template ID and a template key
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A template send refuses a code-form field
- **WHEN** the caller sends an email with a template ID and a subject
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A template send refuses attachments
- **WHEN** the caller sends an email with a template ID and one attachment
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A template send refuses headers
- **WHEN** the caller sends an email with a template ID and headers
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A template send refuses tags
- **WHEN** the caller sends an email with a template ID and tags
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: Headers that are not a mapping send nothing
- **WHEN** the caller sends a code-form email with headers `X-Entity-Ref-ID: order-1234` as a string
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: Tags that are not a mapping send nothing
- **WHEN** the caller sends a code-form email with tags `plan=pro` as a string
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A template send refuses a message category
- **WHEN** the caller sends an email with a template ID and a message category
- **THEN** the SDK refuses the call, through its types or with an argument error
- **AND** no request is made

### Requirement: Argument checks

Before any request, the SDK SHALL check that `to` is one string that is not empty or only whitespace, a distinct ID is a nonempty string, an idempotency key is 1 to 255 visible ASCII characters, and a retry limit is a nonnegative integer.

For the template form it SHALL check that the template ID is a UUID and template data is a mapping. For the code form it SHALL check that the template key is 1 to 400 characters of letters, digits, hyphens and underscores, that a subject is present, that at least one of `html` and `text` is present and each given one is a string, that each reply-to, cc and bcc address is a string that is not empty or only whitespace, that a capture-engagement value and a `sensitive` value are each a boolean, and that a `tracking` value is a boolean or a mapping. It SHALL check attachments as "Attachments" describes.

A failed check SHALL send no request.

#### Scenario: A template ID that is not a UUID sends nothing
- **WHEN** the caller sends an email with template ID `welcome`
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A code-form send without content sends nothing
- **WHEN** the caller sends an email with template key `password-reset` and a subject, and neither HTML nor text
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A blank recipient sends nothing
- **WHEN** the caller sends an email to `"   "`
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A blank cc address sends nothing
- **WHEN** the caller sends a code-form email with cc `["finance@example.com", ""]`
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: A tracking value that is not a boolean or a mapping sends nothing
- **WHEN** the caller sends a code-form email with tracking `"opens"`
- **THEN** the SDK reports an argument error
- **AND** no request is made

### Requirement: Argument error channel

The SDK MAY report a failed argument check as a validation error with an `invalid_*` code, such as `invalid_template_id`, or raise the language's argument error. It SHALL follow the channel of "Error channel".

#### Scenario: posthog-node reports an invalid template ID as a validation error
- **GIVEN** posthog-node
- **WHEN** the caller sends an email with template ID `welcome`
- **THEN** the promise resolves to an error with code `invalid_template_id` and name `validation_error`

### Requirement: Idempotency key

Every send SHALL carry an `Idempotency-Key`. When the caller passes none, the SDK SHALL generate a UUID v4 for that call. Every attempt of one call, retries included, SHALL send the same key.

#### Scenario: Retries reuse the generated key
- **GIVEN** a send without an idempotency key
- **WHEN** the first attempt fails with a `503` and the retry succeeds
- **THEN** both attempts send the same `Idempotency-Key`
- **AND** the key is a UUID v4

### Requirement: Retryable responses

The SDK SHALL retry, up to the retry limit, only a network error or timeout, a `409` with code `idempotency_key_in_flight`, a `429` whose code is neither `quota_limited` nor `upload_quota_exceeded`, and a `503`. It SHALL NOT retry any other response, including a `2xx` without a message ID.

An upload of a file to PostHog's file storage SHALL also be retried, up to the same retry limit, when the storage answers `429`, `500`, `502`, `503` or `504`. The same bytes go to the same signed URL, so a repeated upload is safe.

#### Scenario: A monthly quota is not retried
- **WHEN** the first attempt fails with a `429` and code `quota_limited`
- **THEN** the SDK makes 1 attempt and reports the error code `quota_limited`

#### Scenario: A daily upload quota is not retried
- **WHEN** the request for upload URLs fails with a `429` and code `upload_quota_exceeded`
- **THEN** the SDK makes 1 attempt and reports the error code `upload_quota_exceeded`
- **AND** no send request is made

#### Scenario: A storage error on an upload is retried
- **GIVEN** a send with one attachment that PostHog lacks
- **WHEN** the first upload of the file fails with a storage `502` and the retry succeeds
- **THEN** the SDK uploads the file twice and then sends the email

#### Scenario: A storage refusal on an upload is not retried
- **GIVEN** a send with one attachment that PostHog lacks
- **WHEN** the upload of the file fails with a storage `403`
- **THEN** the SDK uploads the file once and reports the error code `attachment_upload_failed`

### Requirement: Retry timing

Before retry `n`, counting from 0, the SDK SHALL wait about `2^n` seconds with jitter, at most 30 seconds, or the server's `Retry-After` when that is longer. When `Retry-After` is longer than 30 seconds, the SDK SHALL report the error at once instead of waiting.

#### Scenario: A long Retry-After fails at once
- **WHEN** the first attempt fails with a `429`, code `throttled` and `Retry-After: 60`
- **THEN** the SDK makes 1 attempt and reports the error with a retry-after of 60 seconds

### Requirement: Send result

A `2xx` response with a nonempty string `message_id` SHALL produce a result with that message ID, `replayed` (true only when the response says `true`), and the response's warnings, each with a code, a message and an optional fix. The SDK SHALL log each warning. A result means PostHog queued the email, not that it was delivered.

#### Scenario: A replay returns the first send's ID
- **WHEN** the response is `202` with `{"message_id": "msg_1", "replayed": true}`
- **THEN** the result has ID `msg_1` and `replayed` true

### Requirement: Send response without a message ID

A `2xx` response whose body is not JSON, or whose `message_id` is missing, empty or not a string, SHALL produce the error `api_error` with the response's HTTP status, and SHALL NOT be retried.

#### Scenario: An acceptance without a message ID is an error
- **WHEN** the response is `202` with `{}`
- **THEN** the SDK makes 1 attempt and reports the error code `api_error` with status 202

### Requirement: Error fields

An error from a PostHog response SHALL carry the response's `code` unchanged, or `api_error` when it has none. It SHALL carry a message from `detail`, the HTTP status, the field from `attr`, `why`, `fix` and `docs_url` when present, and the server's retry-after. An SDK error without a response, such as `missing_app_host`, SHALL use the same fields with no status.

#### Scenario: A suppressed recipient keeps PostHog's code
- **WHEN** the response is `422` with `{"code": "recipient_suppressed", "detail": "Nope."}`
- **THEN** the error has code `recipient_suppressed`, message `Nope.` and status 422

### Requirement: Error names

An error SHALL carry a `name`, a coarse class for callers that branch on the kind of failure rather than on the exact code. The name SHALL follow the mapping in the Error names table of this spec, which keys on the HTTP status, on the code for `409`, `422` and `429`, and on the code `attachment_upload_failed`, whose status is the storage's.

An error without an HTTP status SHALL be named `service_unavailable` for `network_error`; `validation_error` for a local argument error with an `invalid_*` code, `too_many_attachments` or `message_too_large`; and `application_error` for every other SDK code, such as `client_disabled`, `client_closed`, `missing_app_host` or `unexpected_error`. An SDK MAY report codes of its own for failures that only it can have, such as an unusable HTTP transport or a response too large to read, and SHALL name them by the same rules.

An `attachment_upload_failed` error carries the storage's status, not PostHog's, so the SDK SHALL name it from that status instead: `rate_limit_exceeded` for a `429`, `service_unavailable` for any `5xx`, and `application_error` for a redirect or any other `4xx`.

#### Scenario: A quota error has the quota name
- **WHEN** the response is `429` with code `quota_limited`
- **THEN** the error name is `monthly_quota_exceeded`

#### Scenario: A daily upload quota has the rate limit name
- **WHEN** the request for upload URLs fails with a `429` and code `upload_quota_exceeded`
- **THEN** the error name is `rate_limit_exceeded`

#### Scenario: A reused idempotency key has the idempotency name
- **WHEN** the response is `422` with code `idempotency_key_reused`
- **THEN** the error name is `invalid_idempotent_request`

#### Scenario: Too many attachments is a validation error
- **WHEN** the caller sends a code-form email with 11 attachments
- **THEN** the error has code `too_many_attachments`, name `validation_error` and no status

#### Scenario: A disabled client has the application name
- **GIVEN** a disabled client with a secret key
- **WHEN** the caller sends an email
- **THEN** the error has code `client_disabled` and name `application_error`

#### Scenario: A storage outage on an upload is named from the storage status
- **WHEN** every upload attempt of a file fails with a storage `503`
- **THEN** the error has code `attachment_upload_failed`, name `service_unavailable` and status 503

#### Scenario: A storage rate limit on an upload has the rate limit name
- **WHEN** every upload attempt of a file fails with a storage `429`
- **THEN** the error has code `attachment_upload_failed`, name `rate_limit_exceeded` and status 429

### Requirement: Error channel

The SDK SHALL report an email error through the language's idiomatic channel only. An SDK whose awaited methods do not reject, such as posthog-node, SHALL resolve to `{ data, error }` with exactly one set, and SHALL report an unexpected internal failure as `unexpected_error`. An SDK that raises, such as posthog-python, SHALL raise one email error type for request and SDK failures, and MAY keep argument errors as native exceptions.

#### Scenario: posthog-node never rejects a send
- **GIVEN** posthog-node
- **WHEN** a send fails with a `404`
- **THEN** the promise resolves to `{ data: null, error }` with error code `not_found`

### Requirement: Status read request

`get` SHALL check that the message ID is a UUID before any request, then send `GET {app host}/api/messaging/emails/{message ID in lowercase}/`. It SHALL use the authentication, host rules and retry policy of a send, with no body and no idempotency key.

#### Scenario: The status read uses the key-scoped path
- **WHEN** the caller reads the status of message `01A18356-C56C-0001-E494-7666BC915188`
- **THEN** the request is `GET {app host}/api/messaging/emails/01a18356-c56c-0001-e494-7666bc915188/`

#### Scenario: An unknown message ID is not retried
- **WHEN** the response is `404` with code `not_found`
- **THEN** the SDK makes 1 attempt and reports the error code `not_found`

### Requirement: Status record

A `200` from the status read SHALL produce a record with the ID, the status passed through unchanged, the time PostHog queued the email, the time it reached its status, and the reason or null. A response without an ID, a status or either time SHALL produce an `api_error`. The times MAY be native date-times or ISO 8601 strings.

#### Scenario: A bounced email returns its status and reason
- **WHEN** the response is `200` with `{"id": "01a18356-c56c-0001-e494-7666bc915188", "status": "bounced", "created_at": "2026-10-28T16:27:44.364000Z", "status_at": "2026-10-28T16:30:02.100000Z", "reason": "hard"}`
- **THEN** the record has status `bounced`, reason `hard`, and both times

#### Scenario: A status the SDK doesn't know passes through
- **WHEN** the response is `200` with a valid record whose status is `archived`
- **THEN** the record has status `archived`

### Requirement: Disabled client

A disabled client SHALL send no email request and SHALL report the error `client_disabled`.

#### Scenario: A disabled client sends nothing
- **GIVEN** a disabled client with a secret key
- **WHEN** the caller sends an email
- **THEN** the SDK reports the error code `client_disabled`
- **AND** no request is made

### Requirement: Shutdown

After the client shuts down, it SHALL send no email request and SHALL report the error `client_closed`. Shutdown SHALL wait for email requests in flight, retries included, to settle. Where shutdown takes a timeout, it SHALL wait for them only within the remaining timeout.

An SDK whose email calls block the caller's thread, such as posthog-php, cannot shut down while it waits on a request in its own thread. When such a client closes during a retry wait, the SDK MAY stop the wait, skip the retry, and report the error that started the wait.

#### Scenario: Shutdown waits for a send in its retry backoff
- **GIVEN** a send whose first attempt failed with a `503` and that waits about 1 second to retry
- **WHEN** the caller shuts the client down with a timeout of 30 seconds
- **THEN** shutdown finishes only after the retry settles

#### Scenario: Shutdown keeps to its timeout during a retry backoff
- **GIVEN** a send whose first attempt failed with a `503` and that waits about 1 second to retry
- **WHEN** the caller shuts the client down with a timeout of 100 milliseconds
- **THEN** shutdown finishes within about 100 milliseconds

#### Scenario: A shut-down client sends nothing
- **GIVEN** a client that has shut down
- **WHEN** the caller sends an email
- **THEN** the SDK reports the error code `client_closed`
- **AND** no request is made

#### Scenario: A blocking SDK stops a retry wait when the client closes
- **GIVEN** posthog-php, and a send whose first attempt failed with a `503` and that waits about 1 second to retry
- **WHEN** the client closes during the wait
- **THEN** the SDK makes no retry and reports the error code of the first attempt

### Requirement: Attachments

The code form SHALL take an optional list of attachments. Each attachment SHALL have a filename, the name the recipient sees, and the file's content as bytes, and MAY have a content type, such as `application/pdf`, and a content ID, which shows the file inline where the HTML has `<img src="cid:...">` with that ID. An SDK MAY also take content as a Base64 string.

Before any request, the SDK SHALL refuse:

- more than 10 attachments, with the error `too_many_attachments`;
- an email whose estimated size is over 40,000,000 bytes, with the error `message_too_large`. That is about 29 MB of files;
- an attachment whose filename is empty or only whitespace, or whose content has no bytes, with the error `invalid_attachment` or the language's argument error, as "Argument error channel" allows.

The estimate SHALL be PostHog's: each part of `n` bytes counts `ceil(ceil(n / 3) * 4 * 78 / 76)` bytes, which is Base64 with line breaks every 76 characters. The parts are each file, the UTF-8 HTML (or nothing), and the UTF-8 text, or the HTML again when there is no text. To their sum add 65,536 bytes for headers and MIME boundaries, and 75 bytes for each started 42 bytes of the UTF-8 subject.

An email error for one of these refusals SHALL name `attachments`, or the attachment it is about, as its field.

#### Scenario: Eleven attachments send nothing
- **WHEN** the caller sends a code-form email with 11 attachments
- **THEN** the SDK reports the error code `too_many_attachments`
- **AND** no request is made

#### Scenario: Files over the size limit send nothing
- **WHEN** the caller sends a code-form email with one attachment of 30,000,000 bytes
- **THEN** the SDK reports the error code `message_too_large`
- **AND** no request is made

#### Scenario: A whitespace-only filename sends nothing
- **WHEN** the caller sends a code-form email with an attachment named `"  "` and one byte of content
- **THEN** the SDK reports an argument error
- **AND** no request is made

#### Scenario: An empty file sends nothing
- **WHEN** the caller sends a code-form email with an attachment named `invoice.pdf` and no bytes
- **THEN** the SDK reports an argument error
- **AND** no request is made

### Requirement: Attachment upload

A send with attachments SHALL upload the files before it sends the email:

1. The SDK SHALL hash each file's bytes with SHA-256, as lowercase hex.
2. It SHALL send `POST {app host}/api/messaging/attachments/uploads/` with `{"files": [{"sha256", "size"}]}`, naming each distinct hash once with its size in bytes. This request SHALL use the authentication, host rules and retry policy of a send, with no idempotency key.
3. PostHog answers with `files`, one item per hash. An item with `status` `present` means PostHog already has the file, so the SDK SHALL NOT upload it. An item with `status` `upload` carries a `url`, a `method` and `headers`; PostHog answers `PUT` as the method. An answer that does not give a `url`, a `method` and `headers` for each file PostHog lacks SHALL produce the error `api_error`.
4. The SDK SHALL send each file PostHog lacks to its `url` with the answer's `method` and `headers`, and without the secret key. It SHALL NOT follow a redirect. When the app host uses https, an upload URL that does not use https SHALL produce the error `api_error` before any upload.
5. When every upload succeeds, the SDK SHALL send the email with `attachments` in the body: one reference per attachment, in the caller's order, with `sha256`, `filename`, and `content_type` and `content_id` when set.

Each upload SHALL have at least the client's request timeout. An SDK MAY give an upload more time in proportion to the file's size, such as 10 more seconds for each MB.

#### Scenario: A file PostHog lacks is uploaded before the send
- **GIVEN** a code-form send with one attachment `invoice.pdf` whose SHA-256 is `9f86...`
- **WHEN** PostHog answers the upload request with `{"files": [{"sha256": "9f86...", "status": "upload", "url": "https://storage.example.com/signed", "method": "PUT", "headers": {"Content-Length": "4", "x-amz-checksum-sha256": "n4bQ..."}}]}`
- **THEN** the SDK sends `PUT https://storage.example.com/signed` with the file's bytes, `Content-Length: 4` and `x-amz-checksum-sha256: n4bQ...`, and no `Authorization` header
- **AND** the send body then holds `"attachments": [{"sha256": "9f86...", "filename": "invoice.pdf"}]`

#### Scenario: An upload item without a method sends nothing
- **WHEN** PostHog answers the upload request with an `upload` item that has a `url` and `headers` but no `method`
- **THEN** the SDK reports the error code `api_error`
- **AND** no upload and no send request are made

#### Scenario: A file PostHog has is not uploaded
- **WHEN** PostHog answers the upload request with `status` `present` for every file
- **THEN** the SDK makes no upload and sends the email with a reference for each attachment

#### Scenario: The same bytes are asked for once
- **WHEN** the caller sends a code-form email with two attachments that have the same bytes and different filenames
- **THEN** the upload request names the hash once
- **AND** the send body holds two references, one for each filename

#### Scenario: An upload URL without https sends nothing
- **GIVEN** a client whose app host uses https
- **WHEN** PostHog answers the upload request with an upload URL that starts with `http://`
- **THEN** the SDK reports the error code `api_error`
- **AND** no upload and no send request are made

### Requirement: Attachment upload failure

When the storage answers an upload with a status outside `2xx`, including a redirect, once retries end, the SDK SHALL report the error `attachment_upload_failed` with the storage's status and the attachment as its field, and SHALL NOT send the email. When an upload gets no answer, such as a connection failure or a timeout, once retries end, the SDK SHALL report the error `network_error` with the attachment as its field, and SHALL NOT send the email.

An error from the upload request names fields of that request. The SDK SHALL report the field `files` as `attachments`, and the field `files__N`, or a field under it such as `files__N__size`, as the field of the attachment that entry `N` of the request names. A `404` from the upload request means PostHog has no upload route or the project cannot send email from code; the SDK SHALL report it with the field `attachments`, and with the code `not_found` when the response has no code.

#### Scenario: A storage refusal sends no email
- **WHEN** the storage answers the upload of a file with `403`
- **THEN** the SDK reports the error code `attachment_upload_failed` with status 403
- **AND** no send request is made

#### Scenario: An upload without an answer is a network error
- **WHEN** every upload attempt of a file fails to connect
- **THEN** the SDK reports the error code `network_error` with the attachment as its field
- **AND** no send request is made

#### Scenario: A field of the upload request names the attachment
- **WHEN** the upload request fails with a `400` whose `attr` is `files__0__size`
- **THEN** the error names the attachment of entry 0 as its field, not `files__0__size`

#### Scenario: A storage redirect is not followed
- **WHEN** the storage answers the upload of a file with `307` and a `Location`
- **THEN** the SDK makes no request to the `Location`
- **AND** it reports the error code `attachment_upload_failed` with status 307

#### Scenario: A PostHog without the upload route names the attachments
- **WHEN** the upload request fails with a `404` and a body without a code
- **THEN** the SDK reports the error code `not_found` with the field `attachments`
- **AND** no send request is made

### Requirement: Send message category

The code form SHALL take an optional message category: the key of one of the project's message categories, such as `newsletter`, as a string. The message category belongs to the code form only, as "Send code form" says.

In the body, `category` SHALL be the key as the caller gave it. A category counts as left out when the caller didn't pass it, or passed the unset value of an SDK that marks unset options that way, such as null, nil or None. The SDK SHALL NOT send a default category.

PostHog sends the email in the category with that key. A marketing category skips recipients who opted out of it or of all marketing email, fills `{{ unsubscribe_url }}` with the recipient's preferences link, and adds List-Unsubscribe headers. A skipped recipient is not a send error: PostHog accepts the send. A transactional category only files the email. Without a category, the email is transactional with no category, as before. When the project has no verified sending domain and the PostHog test sender can send for it, a send in a transactional category goes out from the PostHog test sender with the `sandbox_sender` warning, as a send without a category does, and a send in a marketing category is refused with `sandbox_fields_unsupported`.

PostHog can refuse a send in a message category with `400` and one of these codes: `category_not_found` when the project has no category with that key or it is deleted, `marketing_copies_unsupported` when a marketing email has copies, and `sandbox_fields_unsupported` when a marketing email would go out from the PostHog test sender because the project has no verified sending domain. "Error fields", "Error names" and "Retryable responses" apply to them as to any other code. An SDK that types PostHog's error codes as a closed set, such as an enum or a union, SHALL include these three. A retry with the idempotency key of a send PostHog already accepted returns that send's result, even after its category was deleted. `marketing_copies_unsupported` answers a marketing send with `cc` or `bcc`. A marketing send with attachments is refused with `workflow_can_wait`, or with `sandbox_fields_unsupported` when it would go out from the PostHog test sender.

#### Scenario: A category key reaches the send route
- **WHEN** the caller sends a code-form email with category `newsletter`
- **THEN** the body holds `"category": "newsletter"`

#### Scenario: No category leaves the field out
- **WHEN** the caller sends a code-form email without a category
- **THEN** the body has no `category`

#### Scenario: An unknown category keeps PostHog's code
- **WHEN** a code-form send with category `newsletter` fails with a `400` and code `category_not_found`
- **THEN** the SDK makes 1 attempt and reports the error code `category_not_found` with the name `validation_error`
