## Why

posthog-react-native 5.0 sends events through capture v1 and differs from two capture v1 rules
that no spec records yet:

- It follows every redirect the platform follows on a capture request, where `http-client`
  allows only a same-origin `307` or `308`.
- When a request for more than one event times out, it halves its batch size and builds its next
  batches from the queue, each a new request with a new `PostHog-Request-Id`. `capture` starts a new request id only after a `413`
  halving, an eviction, a clear or a restart.

Source: PostHog/posthog-js branch `chore/rn-v5` (`PostHog.sendBatch()` and the capture v1 sender
`fetch` in `packages/react-native/src/posthog-rn.ts`, and the `timedOut` branch of the flush loop in
`packages/core/src/posthog-core-stateless.ts`), raised in review of
[posthog-js#5990](https://github.com/PostHog/posthog-js/pull/5990). The redirect behavior is
documented for users in [posthog.com#23083](https://github.com/PostHog/posthog.com/pull/23083).
[sdk-specs#259](https://github.com/PostHog/sdk-specs/pull/259) covers the rest of React Native 5.0,
including the in-memory AI queue.

## What Changes

- `http-client`: records posthog-react-native 5.0 as a known gap in the capture v1 redirect rule,
  with the reason: React Native's `fetch` follows redirects before the SDK sees a response, and on
  react-native-web `redirect: 'manual'` hides a `307` or `308` behind status `0`.
- `capture`: a client SDK MAY halve its batch size after a request for more than one event times
  out, and its next batches, built from the queue as usual, start new requests with a new
  `PostHog-Request-Id` and `PostHog-Attempt: 1`, as after a `413` halving. posthog-react-native 5.0 does this. Its AI lane also moves a single timed-out AI
  event behind the other queued AI events and sends it later in a new request, an allowed variation.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `http-client`: **Capture v1 transport**
- `capture`: **Capture v1 request headers**

## Impact

- **posthog-react-native 5.0**: the redirect stays a known gap, and the timeout halving is now an
  allowed variation.
- Other SDKs: unaffected. No scenario changes.
