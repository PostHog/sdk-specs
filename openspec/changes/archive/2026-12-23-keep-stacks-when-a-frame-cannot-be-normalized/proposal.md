## Why

`capture-exception` says how frames are ordered ("Stack frame ordering"), that an existing stack
is preserved over a synthesized one ("Stack trace preservation over synthesis"), and what source
context looks like. It says nothing about what happens when the SDK fails *while* turning a stack
string into frames. That gap let posthog-node ship an `$exception` event with no `stacktrace` at
all whenever a single frame's file path could not be normalized, even though every other frame in
that stack parsed fine.

posthog-js closed the gap in two steps, both citing the same failure:

- [posthog-js#6085](https://github.com/PostHog/posthog-js/pull/6085) (merged 2026-12-14) — a stack
  whose parse throws no longer loses the exception: `ErrorPropertiesBuilder.parseStacktrace`
  contains the throw, so the `$exception` is still captured and sibling and child entries of an
  `AggregateError` keep their own stacks
  (`packages/core/src/error-tracking/error-properties-builder.aggregate-errors.spec.ts`).
- [posthog-js#6293](https://github.com/PostHog/posthog-js/pull/6293)
  ([`93cdc31`](https://github.com/PostHog/posthog-js/commit/93cdc310d08e714a4494147f751985ed5379bf16),
  merged 2026-12-23) — the stack itself survives. `nodeStackLineParser` ran `decodeURI` on every
  frame's file name, which is right for percent-encoded `file://` URLs but throws
  `URIError: URI malformed` on a CommonJS path with a literal `%` (`/srv/app/100%/handler.js`).
  The new `decodeFilename` helper returns the name as written when `decodeURI` throws, so the
  frame — and the whole stack — is kept (`packages/core/src/error-tracking/parsers/node.ts`,
  covered by `parsers/node.spec.ts` and
  `packages/node/src/__tests__/extensions/error-conversion.spec.ts`).

The behavior users see changed: exceptions thrown from a path containing `%` now arrive with their
frames instead of with none. That is contract — an SDK that drops a whole stack trace because one
field would not normalize is not conforming — and today it lives only in posthog-js.

## What Changes

- `capture-exception`: new requirement **A frame the SDK cannot normalize does not cost the stack
  trace**, sitting next to "Stack trace preservation over synthesis". Three scenarios: a literal
  `%` in a plain path, a percent-encoded `file://` URL that still decodes, and a stack whose parse
  fails leaving other `$exception_list` entries untouched.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `capture-exception`: one added requirement. No public API or configuration change.

## Impact

Not a breaking change; no existing requirement or scenario text changes.

- **posthog-js / posthog-node**: conforms on `main` as of
  [`93cdc31`](https://github.com/PostHog/posthog-js/commit/93cdc310d08e714a4494147f751985ed5379bf16).
- **Other SDKs**: not audited against this requirement in this change. The rule is stated as the
  canonical target; per-SDK conformance belongs in `compliance/` once each SDK is checked.

## Uncertain — needs human review

The requirement generalizes from one SDK family. posthog-js is the SDK whose parser transforms
frame fields in a way that can throw; whether every other SDK's extractor has an equivalent
failure mode (and whether any of them deliberately drops a stack it cannot fully parse) was not
verified here. Confirm the generalization before treating a non-conforming SDK as a bug.
