## Why

No spec says what a server SDK does with queued events when the host process ends on its own:
a script or agent tool run that captures a few events and then finishes, without calling
`shutdown`. `flush` lists "script exit" as a reason for the app to flush, and `shutdown` bounds
an explicit teardown, but nothing covers the case where the app does neither. SDKs diverge:
some flush on an exit hook, some run a full shutdown from a destructor, and some drop the
events.

[PostHog/posthog-js#6125](https://github.com/PostHog/posthog-js/pull/6125) adds this to
posthog-node. Its first version ran `shutdown()` on `beforeExit` and was replaced, because Node
can keep running after `beforeExit`: a shutdown there stopped flag polling, made `emails.send`
return `client_closed`, and left later captures unsent. The design it landed on is one shared
`beforeExit` listener that flushes every live client against one shared 5s deadline, cancels
sends still in flight at the deadline, keeps the client registered and working, installs nothing
in the edge build, and unregisters on explicit `shutdown()`.

| SDK | Hook | What it does | Where (origin/main) |
|---|---|---|---|
| posthog-node | `beforeExit` (PostHog/posthog-js#6125) | Flushes every live client against one shared 5s deadline, cancels in-flight sends, no teardown | `packages/node/src/flush-on-exit.node.ts` (PR, not yet merged) |
| posthog-python | `atexit` | Flushes lanes, spans and metrics against one shared 1s deadline, then pauses consumers without joining in-flight requests | `posthog/client.py:211, 1798, 4306-4336` |
| posthog-dotnet | `AppDomain.ProcessExit` | `FlushAsync` with a 5s wait per client | `src/PostHog/PostHogClient.cs:168, 643, 704-720` |
| posthog-php | `__destruct` | `shutdown()` | `lib/Client.php:465` |
| posthog-rails | `at_exit` | `shutdown` | `posthog-rails/lib/posthog/rails/railtie.rb:97-104` |
| posthog-rs | `Drop` | `close_lanes_blocking()`, bounded by `shutdown_timeout_ms` | `src/client/blocking.rs:1234`, `src/client/async_client.rs:1464` |
| posthog-elixir | supervisor shutdown | The sender traps exits and sends its batch in `terminate/2` | `lib/posthog/sender.ex:72, 138` |
| posthog-ruby (plain) | none | Events queued at exit are lost | — |
| posthog-java | none | `// TODO handle interrupts? (via addShutdownHook)` | `posthog/src/main/java/com/posthog/java/PostHog.java:83` |
| posthog-go | none | The runtime has no exit hook; apps `defer client.Close()` | — |

## What Changes

- A new `flush` requirement, **Server SDKs flush queued events when the process exits on its
  own**, at SHOULD strength: a server SDK SHOULD flush on a natural-exit hook where the runtime
  offers one. An SDK that does SHALL bound it by one deadline across its queues (SHOULD share it
  across clients), stop and abandon or cancel in-flight sends at the deadline, keep the client
  working where the process can continue after the hook, never throw or change the exit status,
  and install nothing in runtimes without a hook. Explicit `shutdown` stays the guaranteed path.
- Four scenarios: queued events sent on natural exit; a dead endpoint not holding exit past the
  deadline; the client still working when the process continues after the hook; no hook in edge
  or serverless runtimes.
- A per-SDK list of hooks and deadlines in the `flush` spec's lifecycle section, with plain Ruby,
  Java and Go marked as gaps.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `flush`: adds the **Server SDKs flush queued events when the process exits on its own**
  requirement and a natural-exit list under lifecycle behavior.

## Impact

Descriptive for posthog-node (with #6125), posthog-python, and the SDKs whose hook only fires as
the client is destroyed (PHP, Rust, Rails, Elixir). posthog-dotnet gives each client its own 5s
wait, so many clients add up; that is allowed by the SHOULD on a shared deadline. Plain
posthog-ruby, posthog-java and posthog-go have no exit flush; Java could use
`Runtime.addShutdownHook`, plain Ruby `at_exit`, and Go has no hook, so `Close()` stays the only
path there.

- **Acceptance adapters**: no scenarios were added to `acceptance/`. The steps these need (end
  the host process on its own, time its exit, run code after the hook) have no harness binding
  yet, so the scenarios are spec-level only.
