## Context

A flag read that loads definitions runs on the application's thread. Before this change the spec gave it the same exchange rules as a poll, so it waited for exchanges.

## Decisions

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
