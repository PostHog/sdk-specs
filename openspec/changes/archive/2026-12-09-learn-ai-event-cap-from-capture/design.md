## Context

Capture's per-event cap varies per project and moves over time. SDKs held a fixed ceiling, so raised caps were unusable and a stale lower-bound option could not tell the SDK anything the server knew.

## Decisions

- State and verdict are separate signals. The cap is state, sent as a header on every AI response, success or error, the way `Retry-After` is. A refusal is a verdict and stays in the event's `results` entry with `limit` and `size`.
- The result type does not change. `warning` means stored, and SDKs treat unknown results as delivered, so a new result would hide these drops from existing SDKs.
- One learning function takes the header value and each entry `limit`; invalid values are ignored so a bad header can never disable the limit, and a missing header changes nothing.
- The option is a ceiling the caller wants, so the smaller of option and learned cap applies once a cap is known. Before learning, the option is the hint, so a short-lived process with a granted project can state its size up front.
- A size refusal strips content and resends once, even past the retry budget, because the metadata is worth keeping and the single resend cannot loop. A bare 413 comes from the edge proxy, carries no PostHog headers and teaches no cap; only a request carrying exactly one event can be attributed to that event.
- Client SDKs persist the learned cap keyed by the project token so a relaunch starts informed and a token change does not inherit it.

## Risks

- A header that never arrives leaves SDKs at the starting cap or the option, which already delivers the 12000000 default.
- Grants above what the edge proxy accepts stay ineffective; a 413 then triggers the one stripped resend.
