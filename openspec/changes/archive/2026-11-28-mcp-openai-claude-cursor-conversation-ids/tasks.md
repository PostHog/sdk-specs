## 1. Spec delta

- [x] 1.1 Modify **Client conversation ids**: rows for other OpenAI clients, Claude, and Cursor, and
  the printable id shape
- [x] 1.2 Modify **Session identity**: requests whose rows share a key may share a session
- [x] 1.3 Add the matching scenarios to `acceptance/public/mcp-analytics.feature`

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Terminology: a client conversation id is under its row's key

## 3. Validation

- [x] 3.1 Run `openspec validate --specs --strict`
- [x] 3.2 Run `openspec archive` to sync the delta and archive the change

## 4. Downstream follow-ups (separate changes, not this one)

- [ ] 4.1 Each MCP Analytics SDK reads the new rows and passes their derivation vectors
