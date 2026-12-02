## 1. Spec delta

- [x] 1.1 Remove **Send message category**, and add **Retired message category** for the SDKs that published it
- [x] 1.2 Modify **Send code form** so the message category is no longer a code-form input, and keep the test sender rule, `sandbox_fields_unsupported` and `sandbox_recipient_not_member` for category-free sends
- [x] 1.3 Modify **Send request** so the code form body no longer holds `category`
- [x] 1.4 Modify **Scheduled send request** so a scheduled code-form send no longer lists the message category

## 2. Prose alignment (applied at archive, outside the requirement delta)

- [x] 2.1 Update the Purpose, the "Not covered" line, and the code-form rows of the public surface and HTTP mapping tables in `specs/emails/spec.md`

## 3. Acceptance feature

- [x] 3.1 Remove the message-category scenarios from `acceptance/public/emails.feature`, and add unbound `sandbox_fields_unsupported` and `sandbox_recipient_not_member` scenarios for a category-free code send, and a `@requires:retired_email_category` scenario for a set category that fails locally with field `category`, the transactional-only reason, and the PostHog workflow guidance (harness step bindings and `@sdk:server` selection are tracked in `posthog-sdk-test-harness`)

## 4. Validation

- [x] 4.1 Run `openspec validate --specs --strict` and archive the change into `specs/emails/spec.md`
