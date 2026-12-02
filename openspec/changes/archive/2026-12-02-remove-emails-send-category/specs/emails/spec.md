## ADDED Requirements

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

## MODIFIED Requirements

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

## REMOVED Requirements

### Requirement: Send message category

**Reason**: Code-sent emails are staying strictly transactional, so the optional `category` key leaves the code form.

**Migration**: Stop passing a message category on a code send, and send marketing email through a PostHog workflow. An SDK that published the category keeps it deprecated and refuses a set value, as "Retired message category" says. A code send without one keeps its body and sends a transactional email with no category, as before.
