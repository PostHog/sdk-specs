## Why

The `emails` spec lists `cc`, `bcc`, attachments, `tracking` and `sensitive` as not covered, but
all eight server SDKs that ship `emails` (posthog-node, posthog-python, posthog-go, posthog-rs,
posthog-ruby, posthog-dotnet, posthog-php and posthog-elixir) already send them. The SDKs also
share rules the spec does not state: they do not retry the daily upload quota, they retry
transient storage errors on an upload, they refuse a blank recipient, and they name the errors
that only the SDK produces. The next SDK to port `emails`, and every fix to the eight, has no
contract for this behavior.

This change records what most of the eight SDKs ship. Where they disagree, it states the
behavior that most of them share, and the PR lists each SDK that diverges.

## What Changes

- **Send code form**: optional `cc` and `bcc` (one address or a list), `attachments`,
  `sensitive` (a boolean), and `tracking` (`true`, `false`, or a mapping of `opens`, `clicks`
  and `engagement`). The SDK sends `capture_engagement` and `tracking` as given when the caller
  sets both, and PostHog refuses the pair.
- **Send request**: the code-form body holds `cc`, `bcc`, `sensitive`, `tracking` and
  `attachments` only when the caller passed them. One `cc` or `bcc` address becomes a one-item
  list, and an empty list is left out.
- **Argument checks**: `to` must not be blank, a reply-to, cc or bcc address must not be blank,
  `sensitive` is a boolean, and `tracking` is a boolean or a mapping.
- **New Attachments**: the item shape, and the local refusals for more than 10 files
  (`too_many_attachments`), an email over 40 MB after Base64 encoding (`message_too_large`), and
  a blank filename or an empty file (`invalid_attachment`). The size estimate is PostHog's formula.
- **New Attachment upload**: hash each file, ask PostHog which files it lacks, upload those to
  the URL and method PostHog signed, then send SHA-256 references. A failed upload with no answer is `network_error`. An upload uses at least the request
  timeout.
- **New Attachment upload failure**: a storage refusal or redirect is
  `attachment_upload_failed`, and a `404` from the upload route is `not_found` on `attachments`.
  No email is sent.
- **Retryable responses**: a `429` with `upload_quota_exceeded` is not retried. An upload is
  also retried on a storage `429`, `500`, `502`, `503` or `504`.
- **Error names**: names for SDK errors without an HTTP status, for `attachment_upload_failed`
  (`rate_limit_exceeded` for a storage `429`), and for SDK-specific codes.
- **Shutdown**: an SDK whose calls block the caller's thread, such as posthog-php, can stop a
  retry wait at shutdown and report the error instead.
- Prose alignment at archive: the "Not covered" line, the public surface table, the HTTP mapping
  table and the Error names table.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `emails`: the **Send request**, **Send code form**, **Argument checks**, **Retryable
  responses**, **Error names** and **Shutdown** requirements, plus the new **Attachments**,
  **Attachment upload** and **Attachment upload failure** requirements.

## Impact

- **All eight server SDKs**: they already ship the fields and the upload flow. The PR lists each
  SDK whose behavior differs from a new requirement and the change it needs.
- **Client SDKs**: not applicable. Sending needs a secret key.

## Open questions

- Resolved in review: an `attachment_upload_failed` error for a storage `429` is named
  `rate_limit_exceeded`. Three SDKs used it; four used `application_error` and one
  `service_unavailable`.
- Local templates (template data on a code send, the content hash, the upload by key) stay out
  of scope.
