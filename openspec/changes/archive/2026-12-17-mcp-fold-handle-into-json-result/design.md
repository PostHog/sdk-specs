## Context

A minted handle reaches the agent only through the result of the call that minted it. Today that is a
separate text block. Some clients show the model only one text block of a result, so the separate block
can take the place of the tool's own output.

## Decisions

### Fold into the tool's JSON object, else append

The fold applies only when the content is exactly one text block holding a JSON object. A client that
reads one block then still sees both the tool's output and the handle. Any other shape (several
blocks, plain text, a JSON array or scalar) has no safe place for a key, so it keeps the appended block.

### The tool's own `conversation_id` wins

An object that already has a top-level `conversation_id` is left untouched and gets the separate block.
That key is the tool's data. Overwriting it would change what the server returns, and the agent could
not tell the two apart.

### Values must survive, text should

Every other key and value SHALL stay as the tool wrote it. Parsing and serializing again rounds integers
beyond 2^53 in some runtimes (JavaScript, and Go or Rust without arbitrary-precision numbers), and the
tool's ids are often such integers. Inserting the key before the closing brace keeps the text byte for
byte. That is a SHOULD, so an SDK whose JSON library keeps every value exact may serialize again.

### SHALL, not SHOULD

The fold is the canonical target. Keeping the separate block as a MAY would let Gemini's lost first
result stay in an SDK without counting as a gap. SDKs that still append are behind the spec until
they change, as with any other spec change here.

### Existing scenarios stay as written

The "last content block" scenarios of "Client conversation ids" do not name their tool's result. Rather
than edit each one, the requirement states that such a scenario's tool returns one plain-text block,
whose handle still arrives as a separate last block. The acceptance scenarios already use a tool that
returns the text "ok".

## Agent echo

A live check put Claude Code 2.1.351 against a stateless HTTP MCP server that mints handles the way
the SDK does. The prompt made the second call depend on the first result.

| Delivery | Sonnet 5.5 | Haiku 5.5 | Opus 5.5 |
|----------|------------|-----------|----------|
| Separate block | 6/6 echoed | 6/6 echoed | 3/3 echoed |
| Key in the tool's JSON | 6/6 echoed | 6/6 echoed | 3/3 echoed |

When Claude made both calls in parallel, neither carried the handle in either shape. That limit predates
this change. Gemini was not checked live. The report in PostHog/posthog-js#6243 says the fold fixed the
lost result with Gemini.

## Risks

- A tool that returns `structuredContent` and its serialized JSON as text now has one extra key in the
  text. `structuredContent` itself is unchanged.
- An agent that copies the tool's JSON into later arguments might pass `conversation_id` along. It is
  the injected argument, so the SDK strips it as it does today.
