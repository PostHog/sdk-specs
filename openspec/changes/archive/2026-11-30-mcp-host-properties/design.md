## Context

posthog-js#5843 added `resultProperties` to `@posthog/mcp`. Review on that PR asked for a single
context argument and for SDK-owned keys to be ignored, matching posthog-go's `WithProperties`.

## Decisions

### 1. Result properties first, event properties optional

A result exists only after the handler, and only for tool calls. Event properties cover every event
of the request, including the handshake and listings, which have no tool result. Giving the event
properties callback a result would mean calling it twice, or holding every event until the handler
returns. So the spec names two callbacks and makes result properties the one an SDK SHOULD offer.

posthog-go's `WithProperties` is one callback that runs after the handler on every tool call. An SDK
MAY offer that shape instead. It runs with no result when the tool threw, so properties derived from
the request still reach a failed call.

### 2. One list of SDK-owned keys

If a host can rewrite `$mcp_is_error`, that server's error rate stops meaning what the spec says. The
same holds for `$session_id`, `$set`, `$groups`, `$process_person_profile`, the `$exception_*` keys of a
failed call's `$exception`, and `$debug_images` and `$cymbal_errors`, which error tracking reads from
it. Neither callback may set them. The spec uses the `$exception_` prefix, not posthog-go's fixed list,
so a key error tracking adds later is covered too.

Rejected: letting event properties fill an SDK-owned key the SDK left unset. An event's meaning would
then depend on which SDK left which key empty.

Out of scope: the same rule for custom events, the manual API, and identify properties. That would
change other requirements and belongs in its own change.

### 3. Credential redaction applies to host properties

A host that copies a field from a result can copy a token with it. The personal data pass does not
apply, because host properties are values the host chose to send, as with `$mcp_response`.

### 4. The result as the tool produced it

The callback runs before the result goes back, and sees it before the SDK writes a conversation
handle into it, so its properties describe what the tool returned. Running it after the result goes
back would force a copy of every result. `@posthog/mcp` requires a synchronous callback so the result
is not delayed.
