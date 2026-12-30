## 1. Spec delta

- [x] 1.1 Add the **Response size** requirement with scenarios for plain text, multi-byte text,
  structured content, an error, response capture off, the conversation handle, media, truncation, and
  redaction
- [x] 1.2 Modify **Payload capture** to say measuring is not part of the skipped work
- [x] 1.3 Add `$mcp_response_bytes` to "Property reference" and to the response capture row of
  "Configuration"
- [x] 1.4 Add acceptance scenarios

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- 3.1 posthog-js and posthog-python: record the property
- 3.2 posthog-go, posthog-rs, and posthog-ruby: record the property
- 3.3 posthog-sdk-test-harness: step bindings for the new scenarios
