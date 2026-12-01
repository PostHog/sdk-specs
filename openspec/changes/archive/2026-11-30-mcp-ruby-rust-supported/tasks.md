## 1. Spec delta

- [x] 1.1 Modify **Event schema stability** to bind `PostHog::MCP` and `posthog::mcp`

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Applicability: posthog-ruby row names `PostHog::MCP`
- [x] 2.2 `compliance/posthog-ruby.md`: `lib/posthog/mcp/` implements MCP Analytics, not yet audited
- [x] 2.3 `compliance/README.md`: MCP Analytics is a real row for posthog-ruby, not N/A

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Run `openspec archive` to sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 Audit posthog-ruby's MCP Analytics row
- [ ] 4.2 Add a posthog-rs compliance file
