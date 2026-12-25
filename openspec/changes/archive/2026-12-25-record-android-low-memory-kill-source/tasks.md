## 1. Spec update

- [x] 1.1 Confirm the shipped `$exception_source`, level and mechanism values on `posthog-android` `main`
- [x] 1.2 Confirm the canonical source table in `exception-event-metadata` does not list the value
- [x] 1.3 Draft the `MODIFIED Requirements` delta for "Capture category and concrete capture source"

## 2. Sync and validate

- [x] 2.1 Sync the delta into `openspec/specs/exception-event-metadata/spec.md` with byte-exact parity
- [x] 2.2 Validate with `openspec validate --specs --strict --no-interactive` and archive the change under `openspec/changes/archive/2026-12-25-record-android-low-memory-kill-source/`
