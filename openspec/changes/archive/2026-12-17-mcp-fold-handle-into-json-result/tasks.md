## 1. Spec delta

- [x] 1.1 Modify the **Conversation anchoring** requirement as a full copied-and-edited block
- [x] 1.2 Fold the handle into a single JSON-object text block, else append it; keep the tool's own `conversation_id`
- [x] 1.3 Add scenarios for the fold, an object with its own `conversation_id`, several content blocks, and a result that is not a JSON object
- [x] 1.4 Add the matching acceptance scenarios to `acceptance/public/mcp-analytics.feature`

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 posthog-js: fold the handle (PostHog/posthog-js#6248)
- [ ] 3.2 posthog-python, posthog-go, posthog-ruby, posthog-rs: fold the handle, and count a folded key as delivered
- [ ] 3.3 posthog-sdk-test-harness: step bindings for the new scenarios
