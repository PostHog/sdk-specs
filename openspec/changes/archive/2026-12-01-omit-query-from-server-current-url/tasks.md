## 1. Spec delta

- [x] 1.1 Add the "Server request metadata omits the query string" requirement to `tracing-headers`
- [x] 1.2 Point the "Capture request metadata where available" behavior item at the new requirement

## 2. Validation

- [x] 2.1 Run `openspec validate omit-query-from-server-current-url --strict`
- [x] 2.2 Archive the change, syncing the delta into `specs/tracing-headers/spec.md`
- [x] 2.3 Run `openspec validate --specs --strict`
