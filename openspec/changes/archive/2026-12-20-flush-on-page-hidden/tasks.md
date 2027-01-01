## 1. Spec delta

- [x] 1.1 Add one requirement to `flush`, **Browser SDKs send queued events when the page is hidden**
- [x] 1.2 State the synchronous-start, keepalive-transport, no-teardown, requeue-without-duplicates, flush-while-hidden and listener-removal rules
- [x] 1.3 Add the hidden-send, visible-sends-nothing, failed-send, hidden-then-pagehide and page-comes-back scenarios
- [x] 1.4 List each browser SDK's page-hidden behavior under the `flush` spec's lifecycle behavior

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Run `openspec archive` to sync the delta into `specs/flush/spec.md` and archive the change
