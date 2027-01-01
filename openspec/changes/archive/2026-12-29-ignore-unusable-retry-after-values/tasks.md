## 1. Retry-After parsing

- [x] 1.1 Add **A Retry-After value is honored only when it names a future wait** to `retry-queue`,
      with scenarios for a non-numeric value, a non-finite value, a non-positive delay, a past date,
      an unknown-timezone date and a malformed or overflowing date.
- [x] 1.2 Record the allowed variations: whole seconds versus any finite number, an absent wait
      versus a wait clamped to zero, and an optional per-value cap.
- [x] 1.3 Run `openspec validate ignore-unusable-retry-after-values --strict` and resolve all issues.

## 2. Archive

- [x] 2.1 Archive the change so the canonical specs are synced in the same PR, then run
      `openspec validate --specs --strict`.

## 3. Follow-ups outside this change

- [ ] 3.1 SDKs other than posthog-js, posthog-go and posthog-python check their `Retry-After` parser
      against the requirement.
