## 1. Spec delta

- [x] 1.1 Modify **Client conversation ids**: rows for other OpenAI clients, Claude, and Cursor, and
  the printable id shape
- [x] 1.2 Add the matching scenarios to `acceptance/public/mcp-analytics.feature`

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Run `openspec archive` to sync the delta and archive the change

## 3. Downstream follow-ups (separate changes, not this one)

- [ ] 3.1 Each MCP Analytics SDK reads the new rows and passes their derivation vectors
