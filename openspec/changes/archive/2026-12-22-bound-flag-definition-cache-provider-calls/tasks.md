## 1. Verification

- [x] 1.1 Read the merged posthog-go, posthog-python, posthog-ruby and posthog-android (`posthog-server`) changes and confirm the 10-second per-call constant in each
  - `defaultCacheProviderTimeout = 10 * time.Second` (Go), `_FLAG_DEFINITION_CACHE_PROVIDER_TIMEOUT_SECONDS = 10.0` (Python), `CACHE_PROVIDER_CALL_TIMEOUT_SECONDS = 10` (Ruby), `FLAG_DEFINITION_CACHE_PROVIDER_TIMEOUT_MS` (JVM, pre-existing, now applied to the blocking provider surface).
- [x] 1.2 Check that the existing "External flag definition cache providers" requirement does not already state the bound, the serialization rule, or the shutdown ordering
- [x] 1.3 Check open and merged sdk-specs PRs for an existing change covering this

## 2. Spec delta

- [x] 2.1 Add the requirement "Flag definition cache provider calls are time-limited and serialized" with its scenarios

## 3. Archive

- [x] 3.1 Sync the delta into `openspec/specs/flag-definition-loader/spec.md` and archive the change
