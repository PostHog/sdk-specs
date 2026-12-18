## Why

`flush` lists plain Ruby and Java `posthog-server` as gaps under **Natural-exit flush by SDK**: both drop queued events when the process ends without `shutdown` or `close`. Both SDKs are closing that gap, so the list goes stale. The requirement "Server SDKs flush queued events when the process exits on its own" already covers them.

Source:

- Issues: [posthog-ruby#435](https://github.com/PostHog/posthog-ruby/issues/435) and [posthog-android#1054](https://github.com/PostHog/posthog-android/issues/1054).
- Reference: posthog-js [`3f26d34`](https://github.com/PostHog/posthog-js/tree/3f26d349213e2397b4afa60936cf1c2da43a9eca), one shared listener and one 5s deadline (`packages/node/src/flush-on-exit.node.ts:2,47-77`), covered by `packages/node/src/__tests__/flush-on-exit.spec.ts:119,309,336`.
- Ruby and Java: add the merged PRs and `file:line` before this change is archived (task 1.1).

## What Changes

- `flush`: the **Natural-exit flush by SDK** list gets a Ruby line and a Java `posthog-server` line, the Rails line names its 5s timeout, and **Gaps** names only Go.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flush`: lifecycle narrative.

## Impact

Not a breaking change. No requirement or scenario text changes.

- **posthog-ruby** and **posthog-server** (Java): conform once the linked PRs are merged.
- Other SDKs: unaffected.
