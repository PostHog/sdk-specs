## 1. Retry contract

- [x] 1.1 Read the shipped retry in posthog-android#1041 and posthog-ios#1174: the triggers, the request limits, the listener notifications, and the linked-flag replay guard.
- [x] 1.2 Add "Retry the first project configuration load until it succeeds" to `remote-config`, with scenarios for each trigger, the request limits, listener parity, the process-scoped success marker, and linked-flag replay starting after a successful retry.
- [x] 1.3 Run `openspec validate retry-remote-config-after-a-failed-first-load --strict` and resolve all issues.

## 2. Archive

- [x] 2.1 Archive the change so the canonical specs are synced in the same PR, then run `openspec validate --specs --strict`.

## 3. Follow-ups outside this change

- [ ] 3.1 Decide across posthog-android and posthog-ios whether a status the same run cannot recover from (401, 403, 404) should stop the retry, and spec it then.
