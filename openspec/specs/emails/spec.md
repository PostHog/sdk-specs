# Emails Specification

## Purpose

Send one transactional email, such as a password reset or a receipt, to one recipient — from a transactional template in PostHog, or from content the caller's code rendered — now or at a scheduled time on PostHog Cloud, or send a template's email to each of up to 100 recipients in one batch, and read each email's delivery status by its message ID. Every attempt of one call uses the same idempotency key, one per recipient in a batch, so PostHog can deduplicate retries, and an error keeps PostHog's stable code.

## Applicability

Server SDKs only. Every operation needs a secret key (a project secret API key), which must never reach a client. The reference surfaces are `posthog.emails` in posthog-node and `client.emails`, `Emails` and `AsyncEmails` in posthog-python's `posthog.emails`. Other SDKs can use native names, async conventions, and error channels, as the requirements allow.

Not covered: local templates (template data on a code send, the content hash, the upload by key), and the code form on `batch`, which PostHog's batch route takes without `cc`, `bcc`, attachments, headers or tags. A later change specifies local templates and the code form on `batch`. Cancelling, moving or listing scheduled emails is not covered either: PostHog doesn't offer it.

## Public surface

Names below use posthog-node spelling, then posthog-python spelling.

| Operation | Inputs and defaults | Result |
|---|---|---|
| `send`, template form | Required `to`, `templateId` / `template_id`; optional `templateData` / `template_data`, `distinctId` / `distinct_id`, `idempotencyKey` / `idempotency_key` (default: a UUID v4 for the call), `maxRetries` (default: the client's), `scheduledAt` / `scheduled_at` | Send result: `id`, `replayed`, `warnings`, and for a scheduled send the confirmed scheduled time, or none when the email goes out now |
| `send`, code form | Required `to`, `templateKey` / `template_key`, `subject`, and `html`, `text` or both; optional `from` / `from_`, `replyTo` / `reply_to`, `cc`, `bcc`, `attachments`, `sensitive`, `tracking`, `captureEngagement` / `capture_engagement` (deprecated), `headers`, `tags`, plus the same `distinctId`, `idempotencyKey`, `maxRetries` and `scheduledAt` | Send result: `id`, `replayed`, `warnings`, and for a scheduled send the confirmed scheduled time, or none when the email goes out now |
| `batch` | Required `templateId` / `template_id` and 1 to 100 `recipients`, each with required `to` and optional `distinctId` / `distinct_id`, `templateData` / `template_data` and `idempotencyKey` / `idempotency_key` (default: a UUID v4 for the recipient); optional shared `templateData` / `template_data`, `maxRetries` (default: the client's) | Batch result: one result per recipient, in order, with its position, `to`, idempotency key, status (`queued`, `failed` or `unconfirmed`), message ID, `replayed` and error; and `warnings` |
| `get` | Message ID from a send or batch result | Status record: `id`, `status`, `createdAt` / `created_at`, `statusAt` / `status_at`, `reason` |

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
| `send`, code form | the same route, with `{"template_key", "subject", "html" and/or "text", "to", "capture_engagement", "from", "reply_to", "cc", "bcc", "sensitive", "tracking", "headers", "tags", "attachments", "distinct_id"}` | `2xx` with `{"message_id", "replayed", "warnings"}` |
| `send` with a scheduled time | Either form, with `"scheduled_at"` in UTC to the millisecond | `202` with `"status": "scheduled"` and the time, or `"status": "queued"` and `"scheduled_at": null` when the time had passed |
| Upload URLs for attachments, before a send | `POST {app host}/api/messaging/attachments/uploads/` with `{"files": [{"sha256", "size"}]}` | `2xx` with `{"files": [{"sha256", "status", "url", "method", "headers"}]}` |
| Upload of one file | `{method} {url}` (`PUT` today) with the answer's `headers` and the file's bytes, to PostHog's file storage | `2xx` |
| `batch` | `POST {app host}/api/messaging/send/email_batch/` with `{"template_id", "message_data", "recipients": [{"to", "idempotency_key", "distinct_id", "message_data"}]}`, and no `Idempotency-Key` header | `200` with `{"results": [{"message_id", "status", "replayed"} or {"message_id", "error": {"code", "detail", "status", "retryable"}}], "warnings"}` |
| `get` | `GET {app host}/api/messaging/emails/{message_id}/` | `200` with `{"id", "status", "created_at", "status_at", "reason"}` |

These routes take the project from the secret key, so the path names no project. They accept project secret API keys only. The upload of a file goes to the storage URL that PostHog signed, without the secret key.

The status is one of `scheduled`, `queued`, `sent`, `failed`, `delivered`, `bounced`, or `complained` today, and new statuses can appear.

## Error names

| Response | Name |
|---|---|
| `missing_secret_key`, or `401` | `missing_api_key` |
| `400` | `validation_error` |
| `403` | `invalid_permission` |
| `404` | `not_found` |
| `409` with `template_outdated` | `validation_error` |
| `409` with `batch_unavailable` | `application_error` |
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
| Another SDK error with no HTTP status, such as `client_disabled`, `client_closed`, `missing_app_host`, `scheduling_requires_cloud` or `unexpected_error` | `application_error` |
| Anything else | `application_error` |

## Batch errors

How a batch's request fails as a whole. A recipient is Failed when PostHog didn't send its email, and Unconfirmed when PostHog may still send it. Every Unconfirmed recipient keeps its idempotency key and the advice to send it again with that key. When any recipient is Unconfirmed, the error of the call never says the emails weren't sent.

| What happened | Recipients | The error |
|---|---|---|
| A failure before the request, such as a failed argument check, `missing_secret_key`, `missing_app_host`, `client_disabled` or `client_closed` | Every recipient fails, and no request is made | The check's code |
| `409` with `batch_unavailable` | Every recipient Failed | `batch_unavailable`: batch sends aren't available for the project, so send each recipient on its own with `send`, with its key and the email the batch would have sent |
| `409` with any other code, or with no code | Every recipient Unconfirmed | PostHog's code, or `api_error`; says PostHog didn't confirm the emails, never that they weren't sent; `idempotency_key_in_flight` is retried first |
| `413` | Every recipient Failed | PostHog's code, or `content_too_large` when it has none or it isn't a string or is empty or only whitespace, with advice to split the recipients into smaller batches, or for one recipient to make the email smaller |
| `400` with `content_too_large` | Every recipient Failed | `content_too_large`, with PostHog's message and no advice to split |
| `404` that names no field, with code `not_found`, `api_error`, or none | Every recipient Failed, and nothing was sent | `not_found` with status 404: no template with this ID, or batch sends aren't available for this project |
| Any other refusal, such as a `400`, `403`, `422`, or `429` once the retries are spent | Every recipient Failed | PostHog's code |
| A network error, a timeout or a `5xx`, once the retries are spent | Every recipient Unconfirmed | The last attempt's code; says PostHog didn't confirm the emails, never that they weren't sent |
| A `2xx` without a result for each recipient | Every recipient Unconfirmed | `api_error`, not retried; says PostHog didn't confirm the emails |
| Any refusal of a retry of the whole batch after an earlier attempt of the same call got no usable answer | Every recipient Unconfirmed | Says some emails may have gone out, never that nothing was sent, and advises sending each recipient again with the same email and key |

## Requirements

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

The code form SHALL hold `template_key`, `subject`, `to`, and `html`, `text` or both. It SHALL hold `capture_engagement`, `from`, `reply_to`, `cc`, `bcc`, `sensitive`, `tracking`, `headers`, `tags`, `attachments` and `distinct_id` only when the caller passed them. A reply-to, cc or bcc given as one address SHALL be sent as a one-item list. An empty reply-to, cc, bcc or attachments list, and an empty or unset headers or tags mapping, SHALL be left out of the body. `attachments` SHALL hold the references that "Attachment upload" describes, not the files' bytes.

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

The code form SHALL take a required template key and subject, with `html`, `text` or both, and SHALL take an optional sender address, an optional reply-to of one address or a list of addresses, an optional capture-engagement flag, deprecated in favor of the `tracking` option, which PostHog treats as on when left out, optional email headers, a mapping of header names to string values that PostHog puts on the email itself, not on the HTTP request, and optional tags, a mapping of tag names to string values that PostHog adds to the email's events. The template key names the email so PostHog can group its metrics, logs and status under it; it is not a template stored in PostHog. PostHog sends the content as given and does not store it.

The code form SHALL also take optional `cc` and `bcc`, each one address or a list of addresses that get a copy, a hidden one for `bcc`; optional attachments, as "Attachments" describes; an optional `sensitive` flag, which marks an email that carries login links, reset tokens or codes; and an optional `tracking` setting: `true` to turn on opens, clicks and engagement events, `false` to turn off all tracking, or a mapping that turns `opens`, `clicks` and `engagement` on or off one by one. Left out, PostHog chooses the defaults for `sensitive` and `tracking`. An SDK whose language types these fields MAY take `cc` and `bcc` as a list only.

The SDK SHALL check only that headers and tags are each a mapping, and SHALL send them as given. PostHog decides which header names, tag names and values a send takes, and refuses the rest, so the SDK SHALL NOT check them.

PostHog refuses a send that sets both `capture_engagement` and `tracking`. The SDK SHALL send both as given when the caller sets both, and SHALL report PostHog's refusal as it reports any other.

When the project has no verified sending domain and the PostHog test sender can send for it, a code send PostHog newly takes goes out from the PostHog test sender with the `sandbox_sender` warning. PostHog refuses a code send that would go out from the test sender with `cc`, `bcc`, attachments, headers or tags with `400` and the code `sandbox_fields_unsupported`. Otherwise the test sender sends only to the verified email address of an active member of the project's organization. When PostHog finishes that check at intake and the recipient fails it, it refuses the send with `422` and the code `sandbox_recipient_not_member`. PostHog can take a send whose recipient it has not checked yet, and it checks every send it took, such as a scheduled send, again before delivery: a recipient that fails that check gets no email, and the status read returns the status `failed` with a reason such as `not_member` or `ambiguous_member`, not an error code. A project that emails customers needs a verified sending domain. "Error fields", "Error names" and "Retryable responses" apply to both codes as to any other code. An SDK that types PostHog's error codes as a closed set, such as an enum or a union, SHALL include `sandbox_fields_unsupported` and `sandbox_recipient_not_member`.

The shared send inputs (the recipient, the distinct ID, the idempotency key and the per-send retry limit) apply to both forms.

One call SHALL carry exactly one form. The SDK SHALL refuse, before any request, a call that names neither form, a call that names both, and a call that sets a field belonging to the other form, such as template data on a code send or a subject on a template send. Capture engagement, `cc`, `bcc`, attachments, `sensitive` and `tracking` belong to the code form only: a template made in PostHog sets its own recipients, files and tracking, and follows the project's engagement setting.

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

#### Scenario: A test-sender refusal keeps PostHog's code
- **WHEN** a code-form send with tags `{"plan": "pro"}` fails with a `400` and code `sandbox_fields_unsupported`
- **THEN** the SDK makes 1 attempt and reports the error code `sandbox_fields_unsupported` with the name `validation_error`

#### Scenario: A test-sender recipient refusal keeps PostHog's code
- **WHEN** a code-form send fails with a `422` and code `sandbox_recipient_not_member`
- **THEN** the SDK makes 1 attempt and reports the error code `sandbox_recipient_not_member` with the name `validation_error`

### Requirement: Retired message category

An SDK that published a message category on the code form SHALL keep it as a deprecated input, so code that sets it still compiles, and SHALL never send `category`. A send that sets it to any value, the empty string included in a dynamic language, SHALL fail before any request with `invalid_form` and the field `category` (or the SDK's own name for it), say that code-sent emails are transactional only, and point marketing email to a PostHog workflow. An SDK in a language without a separate unset value, such as Go's empty string, SHALL treat that value as unset. An SDK that already took an explicit null, such as PHP's `null` or Elixir's `nil`, as unset SHALL keep doing so. A send that leaves it unset SHALL build the same request as a send from an SDK that never had it. When the same send also fails another local check, such as another argument, a disabled or closed client, or a missing secret key or app host, the SDK MAY report that error first; it still sends nothing. The unbound acceptance case for a set category carries `@requires:retired_email_category`, so once email harness bindings and `@sdk:server` selection are in place, the harness runs it only for an SDK that declares that it published the category. An SDK that never published a message category SHALL NOT add one.

#### Scenario: A set category sends nothing and points to workflows
- **WHEN** the caller sends a code-form email with `category` `"newsletter"` from an SDK that published it
- **THEN** the send fails with `invalid_form` and the field `category`, makes no request, and the error points marketing email to a PostHog workflow

#### Scenario: An unset category leaves the request unchanged
- **WHEN** the caller sends a code-form email without `category` from an SDK that published it
- **THEN** the request body holds no `category` and matches the body of the same send from an SDK that never had it

#### Scenario: An empty category string is refused in a dynamic language
- **WHEN** the caller of an SDK with a separate unset value, such as posthog-node, sends a code-form email with `category` `""`
- **THEN** the send fails with `invalid_form` and the field `category`, and makes no request

#### Scenario: A language's unset value keeps the send
- **WHEN** the caller sends a code-form email with Go's `Category` `""`, or with PHP's `category` `null` or Elixir's `category` `nil`
- **THEN** the request body holds no `category` and the send goes out as before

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

### Requirement: Scheduled send request

`send` SHALL take an optional scheduled time, `scheduledAt` / `scheduled_at`, in either form, as the language's date-time or an ISO 8601 time with a UTC offset. The SDK SHALL round the time up to the next millisecond and send it in the body as `scheduled_at`, an RFC 3339 time in UTC with milliseconds. A scheduled code-form send SHALL take every field of the code form, `cc`, `bcc`, attachments, `sensitive` and `tracking` included, and SHALL upload its attachments as "Attachment upload" describes before it sends the email. A send without a scheduled time SHALL carry no `scheduled_at`. A time without a UTC offset, or one that isn't a real calendar time, such as `2026-02-30T09:00:00Z`, SHALL fail the argument check with `invalid_scheduled_at`, and SHALL NOT be normalized into another time. The SDK SHALL NOT refuse a time for being in the past or more than 7 days ahead: PostHog sends a passed time now, and refuses a time more than 7 days after the request with `400` and `scheduled_too_far`.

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
