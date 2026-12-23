## 1. Spec update

- [x] 1.1 Check `posthog-js` `origin/main` `packages/core/src/utils/sensitive-values.ts` for current Visa prefix and length rules
- [x] 1.2 Verify Luhn and substring matching for `4479667352342682672` (valid 19-digit Visa test PAN) and `4479667352342682673` (invalid Luhn with no matching shorter card substring)
- [x] 1.3 Draft the `MODIFIED Requirements` delta for `session-replay-privacy` ("Mobile replay network masking callback")
- [x] 1.4 Extend `acceptance/private/session-replay-privacy.feature` with the 19-digit Visa test vectors

## 2. Sync and validate

- [x] 2.1 Sync the delta into `openspec/specs/session-replay-privacy/spec.md` with byte-exact parity
- [x] 2.2 Validate with `openspec validate --specs --strict --no-interactive` and archive the change under `openspec/changes/archive/2026-12-23-scrub-19-digit-visa-pans/`
