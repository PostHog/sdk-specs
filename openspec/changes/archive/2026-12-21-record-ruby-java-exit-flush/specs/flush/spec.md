## Narrative alignment

When syncing this delta, update **Natural-exit flush by SDK**:

- Add **Ruby:** a process-wide `at_exit` flushes every live client without tearing it down, within one 5s budget for the whole process: the block re-arms when an event is captured after it ran, and every run draws on the same budget, where Node sets a fresh deadline per `beforeExit`; each client stops after two consecutive failed uploads during the exit flush, a client that was shut down is skipped, and a forked child drops the parent's queue and gets its own 5s budget (`lib/posthog/internal/exit_flush.rb`).
- Add **Java (`posthog-server`):** one JVM shutdown hook per client waits up to 5s for a daemon flush of the event queue (which can keep running until the JVM halts if other hooks outlast it), stops at the first failed batch and doesn't close the client; the JVM runs the hooks in parallel; `close()` removes the hook once its flush finishes, unless an interrupt cuts that flush short (`posthog-server/src/main/java/com/posthog/server/internal/PostHogExitFlush.kt`).
- Change **Rails:** `at_exit` runs the Ruby exit flush, then shuts down Logs (up to its 2s cap) and `PostHog.client` with what is left of that same 5s budget (`posthog-rails/lib/posthog/rails/railtie.rb`).
- In **Gaps**, remove plain Ruby and Java `posthog-server`. Go stays.

- After the list, add: Ruby `at_exit` and the JVM hook also run on SIGTERM, SIGINT, `exit` and `System.exit`, where Node's `beforeExit` doesn't; neither runs on `exit!`, `Runtime.halt` or SIGKILL.

No requirement changes.
