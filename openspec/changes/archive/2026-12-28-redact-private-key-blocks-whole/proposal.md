## Why

"Payload privacy" lists the credential passes an SDK SHALL run over captured MCP strings. Every pass
on that list judges one space-free word, a JSON member value, or a URL field. A PEM or PGP private key
block is none of those: its markers (`-----BEGIN RSA PRIVATE KEY-----`) hold spaces, so the word-level
detectors split the block and never see it whole, and its body crosses raw newlines, so the JSON member
pass stops inside it. A tool that received or returned a key block therefore sent the key material to
`$mcp_parameters`, `$mcp_response`, `$mcp_error_message`, `$exception`, `$mcp_intent`, and
`$mcp_input_requests`.

Two SDKs now redact a key block whole, outside the passes the spec lists: posthog-python
(PostHog/posthog-python#1217) and posthog-go (PostHog/posthog-go#536). The spec only covers this under
the SHOULD on "other credential-shaped values", so the behavior is optional today and the two
implementations are the only record of what it does. This change makes whole-block redaction a SHALL
and states the shape the two SDKs settled on.

## What Changes

- **Payload privacy**: the SDK SHALL redact whole every private key block in a captured string, from a
  `-----BEGIN … PRIVATE KEY-----` or `-----BEGIN … PRIVATE KEY BLOCK-----` header through the matching
  `-----END` marker, or through the end of the string when no footer follows it. The block goes before
  the word-level passes read the string, so a credential glued to a block cannot hide inside the block's
  text, and the text on each side of a removed block is still judged on its own.
- The requirement records that a block which opens inside one JSON string and closes in a later one
  takes the JSON between the two with it, so a captured string MAY stop being valid JSON. No credential
  stays; the JSON-validity promise of the JSON member pass does not extend to key blocks.
- Three scenarios, in the spec and in `acceptance/public/mcp-analytics.feature`: a key block in a result
  is redacted whole, a block cut off before its footer runs to the end of the string, and a credential
  beside a block is redacted too.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: the **Payload privacy** requirement.

## Impact

posthog-python and posthog-go redact PEM blocks whole today. posthog-python's header pattern does not
accept PGP's ` BLOCK` suffix, so a `-----BEGIN PGP PRIVATE KEY BLOCK-----` block is still split there;
it is behind this spec until that pattern widens. posthog-ruby, posthog-js, posthog-rs, and the other
SDKs with MCP instrumentation do not redact key blocks at all and are behind the spec until they do.

The broader header is the winner because it is strictly safer: no tool writes a PGP private key block
it wants captured, and the narrower pattern leaks one.
