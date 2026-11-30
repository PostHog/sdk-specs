## 1. Spec delta

- [x] 1.1 Add **Host properties**
- [x] 1.2 Add the matching scenarios to `acceptance/public/mcp-analytics.feature` under
  `@mcp_host_properties_capable`

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Configuration: event properties and result properties rows

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Run `openspec archive` to sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 `@posthog/mcp`: ignore every SDK-owned key in `eventProperties` and `resultProperties`, and
  redact credentials in host properties
- [ ] 4.2 posthog-python: the same for `event_properties`, and add result properties
- [ ] 4.3 posthog-rs: add event and result properties
