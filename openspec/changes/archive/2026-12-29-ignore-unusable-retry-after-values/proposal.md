## Why

`retry-queue` says what an honored `Retry-After` does — it is a floor applied after jitter, clamped
to the SDK's backoff ceiling — but never says which header values are honored at all. The shipped
SDKs already agree on that, and three of them converged on it independently:

- posthog-js `packages/core/src/utils/retry-after.ts` reads whole-value delta-seconds or an
  HTTP-date, ignores anything else, ignores a non-positive delay or a past date, reads the obsolete
  `asctime` form as GMT, and caps a honored wait at 5 minutes.
- posthog-go `parseRetryAfter` reads whole-value seconds or an HTTP-date and reports "no wait" for a
  non-positive delay or a past date.
- posthog-python aligned its two transport parsers with its evaluations transport in
  [posthog-python#1452](https://github.com/PostHog/posthog-python/pull/1452): non-finite values
  (`nan`, `inf`, `-inf`) are rejected instead of reaching the sleep interval, negative values clamp
  to zero, an RFC 5322 date with the unknown-offset `-0000` is read as UTC instead of raising, and
  an overflowing date is caught.

Without the rule in the spec, each SDK rediscovers it from a bug: a `nan` wait, a negative wait that
retries immediately, or a `TypeError` on a naive date. The header comes from proxies and CDNs as
much as from PostHog, so unusable values are ordinary traffic.

## What Changes

- `retry-queue` gains **A Retry-After value is honored only when it names a future wait**:
  - A value is honored only when the whole trimmed header is delta-seconds or a future HTTP-date;
    anything else is ignored and the retry uses the SDK's own computed backoff.
  - Whole-value parsing only — `10 minutes` is not 10 seconds — and non-finite values are ignored.
    Whether an SDK accepts fractional seconds is allowed variation.
  - A non-positive delay, or a date at or before now, names no wait and never shortens the backoff,
    whether the SDK reports it as absent or clamps it to zero.
  - A date with an absent or unknown timezone (`asctime`, `-0000`) is read as UTC, and a malformed
    or overflowing date is ignored rather than raising.
  - An honored value stays subject to the existing floor, jitter and ceiling rules; capping a single
    `Retry-After` (5 minutes in posthog-js) stays allowed.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `retry-queue`: new requirement **A Retry-After value is honored only when it names a future wait**.

## Impact

- Specs only. No acceptance features change: the rule covers header parsing, which the existing
  `Retry-After` scenarios in `retry-queue` and `capture` exercise only with well-formed values.
- posthog-js, posthog-go and posthog-python already satisfy the requirement. Other SDKs that read
  `Retry-After` should check their parser against it; the likely gaps are a numeric-prefix parse, a
  negative delay used as an immediate retry, and a naive date.
