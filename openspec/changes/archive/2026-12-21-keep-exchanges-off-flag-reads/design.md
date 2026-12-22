## Context

In some SDKs, such as posthog-python, a load that a flag read starts runs on the application's thread. Before this change the spec gave it the same exchange rules as a poll, so the read waited for exchanges. Others, such as posthog-go, hand the load to a background worker, so the read does not wait for it.

## Decisions

### Limit the rule to loads on the read's thread

`flag-definition-loader` lets a read-started retry run in the background and recommends it for SDKs that keep fetches off the read path. There, waiting for an exchange and sending the request again after a `401` cost the read nothing and recover sooner, so those loads keep the poll rules.

Alternative rejected: "a flag read SHALL NOT wait for a token exchange after the first". Reads may also wait for a load they did not start. In posthog-go they wait for the whole initial load, including a second exchange after a `401`, and in posthog-python a read with polling off waits up to 10 seconds for a load in flight on another thread. `flag-definition-loader` covers those waits.

### Wait for the first exchange only

Before the first exchange completes, the client has no token, and a read-started load could only skip its request. Waiting for that exchange is the same cost as waiting for a first definitions load with a key, which `flag-definition-loader` already allows ("The read that starts a retry MAY wait for it"). After the first exchange, the client either holds a token or has a known failure and retry time, so the read loses little by not waiting.

"Completed" includes a failed first exchange. Otherwise an exchange that keeps failing would make every read-started load wait for each retry.

Alternative rejected: never wait, even for the first exchange. A read-started first load would then always skip, and a polling-off SDK would answer the first reads with no definitions even when PostHog is healthy.

### Run due exchanges in the background, rather than skip them

With polling off, read-started retries are the only loads until a manual refresh. A read that skipped a due exchange would never get a new token. Starting it in the background gets one at no cost to the read, and the single in-flight exchange still bounds the traffic.

### After a `401`, don't send the request again

Sending it again needs the new token, so the read would have to wait. Step 5 still starts the window and the exchange, so the cost limit ("one exchange every 5 minutes") holds. The next read-started load or poll uses the new token. Steps 1, 3 and 4 involve no wait and are unchanged.

## Risks

- After a `401` on a read-started load, local evaluation stays on the old definitions (or none) until the next load. With polling off and no definitions loaded, that is the next read after the loader's backoff.
