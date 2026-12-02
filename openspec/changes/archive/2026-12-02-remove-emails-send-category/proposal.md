## Why

Code-sent emails are staying strictly transactional, so message category support on code sends is being reverted. `2026-11-10-add-emails-send-category` added an optional `category` key to the code form of `emails.send`. The SDK changes that implement it are being reverted too: posthog-node (PostHog/posthog-js#5638) and posthog-go (PostHog/posthog-go#435). Their recent releases (`posthog-node@6.3.0` and posthog-go `v2.9.0`) shipped shortly before this decision while the server feature flag was disabled.

## What Changes

- **Removed `Send message category`**: the code form no longer takes `category`, and the refusal codes `category_not_found`, `marketing_copies_unsupported` and `sandbox_fields_unsupported` leave the contract with it.
- **`Send code form`**: drops the message category from the code form's inputs and from the one-form rule.
- **`Send request`**: the code form body no longer holds `category`.
- Prose alignment at archive: the Purpose, the "Not covered" line, the code-form rows of the public surface and HTTP mapping tables, and the scheduled send's list of code-form fields.
- `acceptance/public/emails.feature`: drops the message-category scenarios.
- The `Error names` wording from the earlier change stays: "a coarse class" still reads clearer than "a coarse category".

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `emails`: the **Send code form** and **Send request** requirements, and the removed **Send message category** requirement.

## Impact

- **Server SDKs**: an SDK that added `category` to the code form removes it. A send without `category` keeps today's body.
- **Client SDKs**: not applicable. Sending needs a secret key.
