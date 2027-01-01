## 1. Spec delta

- [x] 1.1 Modify the **Payload privacy** requirement as a full copied-and-edited block
- [x] 1.2 Require whole-block redaction of PEM and PGP private key blocks, before the word-level passes
- [x] 1.3 Record the footerless-block and JSON-validity limits
- [x] 1.4 Add scenarios for a block in a result, a footerless block, and a credential beside a block
- [x] 1.5 Add the matching acceptance scenarios to `acceptance/public/mcp-analytics.feature`

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 posthog-python: widen the block header to accept PGP's ` BLOCK` suffix
- [ ] 3.2 posthog-ruby, posthog-js, posthog-rs: redact private key blocks whole
- [ ] 3.3 posthog-sdk-test-harness: step bindings for the new scenarios
