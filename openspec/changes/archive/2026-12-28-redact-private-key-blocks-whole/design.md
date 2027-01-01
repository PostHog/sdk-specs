## Context

The passes of "Payload privacy" are all narrow by design: a key list matched against whole keys, a
PostHog token matched between word boundaries, URL fields, JSON member values that stop at the first
raw newline, and an entropy-style check on one space-free word. That narrowness is what keeps field
names such as `Get_Organization_Memberships` out of the redactions.

A private key block defeats every one of them. `-----BEGIN RSA PRIVATE KEY-----` holds spaces, so the
word detectors see `-----BEGIN`, `RSA`, `PRIVATE`, and `KEY-----` apart. The base64 body wraps at
newlines, so a block under a `"private_key"` member ends the member's value at its first line break and
leaves the rest of the key in the string. The binary-data placeholder needs 10,240 characters from one
alphabet, which a 1,700-character RSA key with its markers is not.

## Decisions

### Match the block, not its contents

The block is recognized by its markers and replaced whole. Trying to redact the body alone means
deciding where it ends, which is the same problem.

### A footerless block runs to the end of the string

Truncation to a property limit cuts a long key off before its `-----END` marker. Stopping at the cut
would leave the surviving body raw. Running to the end of the string loses text after the header that
is not key material, which is the cheap direction of the trade.

### Blocks go before the word-level passes

A block is removed from the text before the detectors below it run, so the text on each side of it is
judged on its own. Without that, a credential glued to a block (`sk-live-123-----BEGIN …`) sits in one
space-free word too long for the known-format scan, and survives. This is why the requirement states
the order rather than leaving the passes unordered.

### JSON validity is not promised across a block

The JSON member pass writes `"[redacted]"` so a captured JSON text stays parseable. A block that opens
inside one JSON string and closes in a later one spans the quotes and brackets between them, and taking
it whole takes those too. posthog-go tried repairing the JSON around such a block
(PostHog/posthog-go#486) and each repair opened a new leak, so both SDKs accept invalid JSON here. The
requirement says so rather than leaving implementers to rediscover it.

### The header accepts PGP's ` BLOCK`

`-----BEGIN PGP PRIVATE KEY BLOCK-----` is the standard armor header for a PGP secret key. posthog-go
accepts it; posthog-python does not yet. The spec states the wider form because the narrower one leaks
a real key format, and widening a redaction pattern costs an SDK nothing it wants to keep.

## Risks

- Over-redaction: a document that quotes a key block's markers without key material loses the quoted
  text. No captured property is a key-management tool's documentation in practice, and the cost is text
  the host already holds.
- A captured string that held a cross-string block is no longer parseable as JSON by a downstream
  consumer of `$mcp_response`. Listed as a known limit in the requirement.
