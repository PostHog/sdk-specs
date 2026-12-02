## MODIFIED Requirements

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

## ADDED Requirements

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
