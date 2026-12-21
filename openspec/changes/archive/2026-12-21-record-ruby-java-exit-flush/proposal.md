## Why

`flush` lists plain Ruby and Java `posthog-server` as gaps under **Natural-exit flush by SDK**: both drop queued events when the process ends without `shutdown` or `close`. Both SDKs are closing that gap, so the list goes stale. The requirement "Server SDKs flush queued events when the process exits on its own" already covers them.

Source:

- Issues: [posthog-ruby#435](https://github.com/PostHog/posthog-ruby/issues/435) and [posthog-android#1054](https://github.com/PostHog/posthog-android/issues/1054).
- Reference: posthog-js [`3f26d34`](https://github.com/PostHog/posthog-js/tree/3f26d349213e2397b4afa60936cf1c2da43a9eca), one shared listener and one 5s deadline (`packages/node/src/flush-on-exit.node.ts:2,47-77`), covered by `packages/node/src/__tests__/flush-on-exit.spec.ts:119,309,336`.
- Ruby: [posthog-ruby#453](https://github.com/PostHog/posthog-ruby/pull/453) ([`76e3bd2`](https://github.com/PostHog/posthog-ruby/tree/76e3bd2fc7e1ea33ca3a8130a188c2f06ec7fae8)), process-wide `at_exit` and shared 5s budget (`lib/posthog/internal/exit_flush.rb:10,23-82`), client registration, re-arm, failure cutoff, and fork cleanup (`lib/posthog/client.rb:283,1138-1171,1401-1415,1566-1571`), and Rails Logs + client exit shutdown (`posthog-rails/lib/posthog/rails/railtie.rb:103-132`, `posthog-rails/lib/posthog/rails/logs/setup.rb:24`).
- Java (`posthog-server`): [posthog-android#1085](https://github.com/PostHog/posthog-android/pull/1085) ([`5276f00`](https://github.com/PostHog/posthog-android/tree/5276f00169f8b8c7e85093abfa386d5c897e2506)), per-client JVM shutdown hook with 5s timeout (`posthog-server/src/main/java/com/posthog/server/internal/PostHogExitFlush.kt:10,19-56`), hook lifecycle on `setup` and `close()` (`posthog-server/src/main/java/com/posthog/server/PostHog.kt:94,110-123`), and `flushForShutdown` single-failure stop and interrupt handling (`posthog-server/src/main/java/com/posthog/server/internal/PostHogMemoryQueue.kt:159-213`).

## What Changes

- `flush`: the **Natural-exit flush by SDK** list gets a Ruby line and a Java `posthog-server` line, the Rails line names its 5s timeout, and **Gaps** names only Go.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flush`: lifecycle narrative.

## Impact

Not a breaking change. No requirement or scenario text changes.

- **posthog-ruby** and **posthog-server** (Java): both now install exit hooks on `main` via the linked PRs. Three deviations remain from the "Doesn't hold the process open" rule: Ruby's 5s budget bounds how long `ExitFlush` waits rather than cancelling uploads or clearing the worker's flush request if later `at_exit` blocks keep the process alive; Ruby stops waiting after two consecutive failed uploads during the exit flush rather than one; and Java's 5s timeout bounds the hook wait rather than cancelling the daemon drain if other JVM shutdown hooks outlast it.
- Other SDKs: unaffected.
