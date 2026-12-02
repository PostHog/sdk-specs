## Why

Code-sent emails are staying strictly transactional, so message category support on code sends is being reverted. `2026-11-10-add-emails-send-category` added an optional `category` key to the code form of `emails.send`. Six SDKs published it: posthog-node, posthog-go, posthog-dotnet, posthog-php, posthog-elixir and posthog-rs. Each keeps `category` as a deprecated input that it refuses locally and never sends, as "Retired message category" says; posthog-node (PostHog/posthog-js#6030) and posthog-go (PostHog/posthog-go#499) do it first. The server feature flag for categories on code sends is off.

## What Changes

- **Added `Retired message category`**: an SDK that published the category keeps it as a deprecated input, never sends it, and refuses a set value before any request with `invalid_form` and the field `category`, pointing marketing email to a PostHog workflow. A send without it is unchanged.
- **Removed `Send message category`**: the code form no longer takes `category`. The category refusal codes `category_not_found` and `marketing_copies_unsupported` go with it.
- **`Send code form`**: drops the message category from the code form's inputs and from the one-form rule. It keeps the PostHog test sender rule from the earlier change without the category: a code send goes out from the test sender with the `sandbox_sender` warning, only to a verified address of an active organization member (otherwise `send` fails with `sandbox_recipient_not_member` when PostHog finishes that check at intake, and a send it took without finishing it reports `failed` on `get` when the check before delivery refuses it), and one with `cc`, `bcc`, attachments, headers or tags is refused with `sandbox_fields_unsupported`. An SDK with a closed set of codes includes both sandbox codes.
- **`Send request`**: the code form body no longer holds `category`.
- **`Scheduled send request`**: a scheduled code-form send no longer lists the message category among its fields.
- Prose alignment at archive: the Purpose, the "Not covered" line, and the code-form rows of the public surface and HTTP mapping tables.
- `acceptance/public/emails.feature`: drops the message-category scenarios, and adds two unbound scenarios for a code send whose test-sender refusal keeps its code without a retry: `400` with `sandbox_fields_unsupported`, and `422` with `sandbox_recipient_not_member`. A third unbound scenario, tagged `@requires:retired_email_category`, checks that a set category fails locally with `invalid_form` on field `category`, explains that code-sent emails are transactional only, points marketing email to a PostHog workflow, and makes no request. All scenarios in `emails.feature` stay without `@sdk:server` until `posthog-sdk-test-harness` adds email step bindings.
- The `Error names` wording from the earlier change stays: "a coarse class" still reads clearer than "a coarse category".

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `emails`: the **Send code form**, **Send request** and **Scheduled send request** requirements, and the removed **Send message category** requirement.

## Impact

- **Server SDKs**: an SDK that published `category` on the code form keeps it as a deprecated input, never sends it, and refuses a set value locally, as "Retired message category" says; it does not remove it. A send without `category` keeps today's body.
- **Client SDKs**: not applicable. Sending needs a secret key.
