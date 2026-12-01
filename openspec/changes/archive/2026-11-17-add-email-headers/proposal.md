## Why

The send API now takes two optional objects on a code send ([PostHog/posthog#144854](https://github.com/PostHog/posthog/pull/144854), [PostHog/posthog#144855](https://github.com/PostHog/posthog/pull/144855)). `headers` sets up to 8 headers on the email, such as `List-Id`, `List-Unsubscribe` or an `X-` header. `tags` labels the send with names and values that PostHog adds as `$email_tags` to the email's sent, delivered, opened, clicked and bounced events. A caller that sends from code needs both to match what other email APIs offer. The `emails` spec lists neither, so no SDK has a contract to add them against.

This contract needs both PRs merged. Until PostHog takes the fields for a project, which it turns on per team after deploy, a send that carries either one gets a `400` with code `field_not_accepted`. An SDK can ship them before that, since the failure is a refusal and never a silent drop.

## What Changes

- **Send code form**: takes an optional headers mapping and an optional tags mapping. The SDK checks only that each is a mapping and sends it as given. The server decides which names and values it takes, so a change to its rules needs no SDK change. A template send refuses both like the other code-form fields.
- **Send request**: the code-form body holds `headers` and `tags` only when the caller passed a nonempty mapping.
- The "Not covered" line, the public surface table and the HTTP mapping table name `headers` and `tags`. These are outside the requirement delta and are aligned at archive.
- `acceptance/public/emails.feature`: scenarios that send headers and tags and check the body.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `emails`: the **Send request** and **Send code form** requirements.

## Impact

- **posthog-python** and **posthog-node**: add `headers` and `tags` to the code form of `send`.
- **Other server SDKs**: add it on their own schedule.
- **Client SDKs**: not applicable.
