# Evaluate Flags Specification

## Purpose

`evaluate-flags` is the preferred server-side API for evaluating feature flags once for an identity/context and returning a reusable, point-in-time `FeatureFlagEvaluations` snapshot. Snapshot accessors such as `isEnabled(...)` / `is_enabled(...)` and `getFlag(...)` read the frozen result without another evaluation request, lazily report `$feature_flag_called` when a value is actually used, and let `capture(flags: snapshot)` attach the exact decisions used for branching.

This supersedes the older server-side pattern of evaluating through separate boolean, value, payload, structured-result, and bulk getters, or implicitly during capture. It differs from client-side `isFeatureEnabled(...)`, which reads ambient cached flag state. The snapshot API is designed to power all flag reads and event enrichment for one server request/context from the same evaluation.
## Requirements
### Requirement: Server-side snapshot evaluation API

A server SDK SHALL expose a platform-idiomatic `evaluateFlags` / `evaluate_flags` operation that evaluates feature flags for one resolved identity and evaluation context and returns a non-null `FeatureFlagEvaluations` snapshot (name and async/error wrapper per platform convention).

The snapshot is a point-in-time evaluation result, not a renamed boolean check. Calling `evaluateFlags(...)` performs the evaluation; calling `snapshot.isEnabled(key)`, `snapshot.getFlag(key)`, or an equivalent accessor reads the already-created snapshot and SHALL NOT evaluate the flag again or perform network I/O. One snapshot SHALL support any number of flag branches for the same evaluation context.

This capability applies to server SDKs. Client-side `isFeatureEnabled(...)` methods that read ambient cached flag state remain governed by the `is-feature-enabled` capability and are not replaced by this server-request snapshot API.

For server SDKs, the snapshot API supersedes these older call patterns (names vary by platform):

| Older pattern | Snapshot replacement |
| --- | --- |
| `isFeatureEnabled(...)` / `feature_enabled(...)` / `is_feature_enabled(...)` | `evaluateFlags(...).isEnabled(key)` |
| `getFeatureFlag(...)` / `get_feature_flag(...)` | `evaluateFlags(...).getFlag(key)` |
| `getFeatureFlag(key, id, { sendFeatureFlagEvents: x })` and the same per-call option on the other single-flag getters | `evaluateFlags(id).getFlag(key, { sendFeatureFlagEvents: x })`; the option moves to the snapshot read |
| `getFeatureFlagPayload(...)` / `get_feature_flag_payload(...)` | `evaluateFlags(...).getFlagPayload(key)` (a silent payload lookup) |
| `getFeatureFlagResult(...)` / `get_feature_flag_result(...)` | read the value and payload from the same snapshot (or use the platform's rich snapshot result) |
| `getAllFlags(...)` / `get_all_flags(...)` | enumerate snapshot keys and read their values; each value read is tracked as access |
| `getAllFlagsAndPayloads(...)` / `get_all_flags_and_payloads(...)` | enumerate snapshot keys and read values plus payloads; value reads are tracked and payload-only reads are silent |
| `capture(..., sendFeatureFlags: true)` / `send_feature_flags` and equivalents | evaluate once, then pass the snapshot to `capture(..., flags: snapshot)` |

This is a functional migration map. It preserves the caller's control over exposure events, but not every other legacy side effect. A per-call `sendFeatureFlagEvents` value moves to the matching snapshot read, as the snapshot feature flag event control defines, so a migrated call sends the same `$feature_flag_called` events. Snapshot `isEnabled(...)` / `getFlag(...)` calls otherwise report access through `$feature_flag_called`, while key enumeration and payload-only reads are silent. Consequently, folding a data-only bulk map into per-key `getFlag(...)` reads deliberately reports each value used, and migrating Go's historically event-emitting payload getter to snapshot `getFlagPayload(...)` deliberately makes payload-only access silent. Callers that require a legacy data-only bulk shape MAY continue using a retained compatibility method.

Server SDKs MAY retain any of these APIs for compatibility, and formal deprecation status MAY vary by SDK and release policy. Documentation SHALL present `evaluateFlags(...)` as the preferred server composition when flag reads or event enrichment share one identity/evaluation context.

#### Scenario: One evaluation powers multiple flag branches
- **GIVEN** remote evaluation for distinct id "user-123" returns flags "checkout" and "new-nav"
- **WHEN** `evaluateFlags("user-123")` is called
- **AND** `isEnabled("checkout")`, `getFlag("new-nav")`, and `isEnabled("checkout")` are called on the returned snapshot
- **THEN** exactly one direct remote feature-flag evaluation request is made
- **AND** the three snapshot accessor calls make no feature-flag evaluation requests

#### Scenario: Snapshot boolean access is not a direct evaluation call
- **GIVEN** a `FeatureFlagEvaluations` snapshot has already been returned
- **WHEN** `isEnabled("checkout")` is called on that snapshot
- **THEN** the boolean is derived only from the value frozen into that snapshot
- **AND** no current flag definition, evaluated-result cache, or remote endpoint is consulted

### Requirement: Evaluation identity, inputs, and data sources

`evaluateFlags(...)` SHALL resolve a distinct id from the explicit call input or, where the SDK supports request context, from the active request context. It SHALL accept platform-appropriate evaluation inputs for groups, person properties, group properties, local-only evaluation, GeoIP control, and an optional list of flag keys. SDKs that support device-continuity evaluation MAY additionally accept a device id.

The SDK SHALL distinguish the presence of the optional flag-key list from its length. When the list is omitted or null, the call is unscoped and SHALL evaluate all flags available through the SDK's normal evaluation path. When the list is explicitly supplied and empty, the call SHALL return an empty snapshot without consulting an evaluated-result cache, attempting local evaluation, or making a direct remote `/flags` (or equivalent) evaluation request. When the list is non-empty, local evaluation, any direct remote evaluation request, and the resulting snapshot SHALL be scoped to exactly those keys.

The SDK SHALL use a cached evaluated result or attempt local evaluation when its architecture supports either source. When local evaluation does not produce the required set and local-only mode is false, the SDK MAY make at most one direct remote `/flags` (or equivalent) evaluation request for the call.

When local flag definitions are loaded and a non-empty request-time key list includes a key with no local definition, the SDK SHALL treat the requested set as incomplete. If local-only mode is false, the SDK SHALL make one direct remote `/flags` (or equivalent) fallback request using the caller's original requested key scope, including keys that resolved locally, unless the SDK has retained valid missing-key knowledge as described below. This request remains subject to the one-request limit above. A locally resolved value SHALL NOT be overwritten by a remote fallback value for the same key in the resulting snapshot.

An SDK that has a successful local-definition refresh lifecycle SHALL retain negative knowledge for a requested key that is absent from both the loaded local definitions and a clean remote fallback response. A clean response is successful, is not feature-flag quota limited, and reports no errors while computing flags. Retention SHALL use a finite-capacity in-memory store. When adding a new entry at capacity, the SDK MAY evict a previously retained entry; eviction removes knowledge rather than establishing absence, so a later request for the evicted key is eligible to probe again. While knowledge remains retained and valid, the SDK SHALL omit the key without making another fallback request solely for that key. The knowledge SHALL be cleared after every successful local-definition refresh, including a changed response, an unchanged or not-modified response, or a successful shared-cache load, before evaluating a later call. A failed definitions refresh SHALL NOT clear valid knowledge. A remote response SHALL establish negative knowledge only if no successful definitions refresh completed after its request began; implementations SHALL associate an in-flight probe with its definitions generation and discard its omission result when that generation changes. While its knowledge remains retained, this stops new fallbacks caused solely by a permanently missing or deleted key until the next successful definitions refresh, apart from requests already in flight when the knowledge was retained, while allowing newly created flags to be probed again after definitions are refreshed.

Any current-generation remote response that explicitly returns a previously suppressed key SHALL immediately remove that key's negative knowledge, even when another unresolved key caused the fallback. A clean omission SHALL establish negative knowledge only for unknown missing keys that were assigned to that existence probe when it began, or for a key with retained positive knowledge as described below. A key whose negative knowledge was already retained when a request began MAY be included in that request to preserve original scope, but an omission from that request SHALL NOT refresh or reinstall its negative knowledge. A failed remote response, a quota-limited response, or a response that reports errors while computing flags SHALL NOT establish negative knowledge. A later evaluation for the same identity and requested scope SHALL remain eligible to make a new direct fallback request, even when a general evaluated-result cache contains the inconclusive response. An SDK without a successful local-definition refresh lifecycle MAY continue probing on each call rather than retain knowledge that it cannot safely invalidate.

Before negative knowledge is established, concurrent evaluations that overlap on the same unknown missing key SHALL coordinate while that key's existence probe is in flight. If the shared probe establishes negative knowledge for the key before an overlapping evaluation stops waiting, and that knowledge is still retained and valid when the evaluation decides whether to fall back, the evaluation SHALL NOT make a duplicate request when it has no other reason to fall back. A clean omission that does not establish negative knowledge, for example because another probe in the same generation returned the key, or knowledge that was cleared before the decision, SHALL NOT suppress the waiter's own fallback. If the response returns the key, its value or payload SHALL NOT be reused for a waiter whose complete evaluation context differs. Evaluation-affecting context includes the distinct id, device id where supported, groups, person properties, group properties, GeoIP control, requested key scope, and any other input sent to remote evaluation. Such a waiter SHALL make its own fallback before producing its snapshot, unless the key no longer needs remote evaluation when it decides, for example because valid negative knowledge was retained for the key after the positive response. An evaluated-result cache MAY satisfy a waiter only when its entry is safely reusable for that complete context. Evaluations with disjoint missing-key sets SHALL be able to begin their direct fallbacks independently. When one evaluation's missing-key set contains both a key with an in-flight probe and a different uncoordinated key, it SHALL wait for the overlapping probe to settle, or until it is released early as described below, before deciding whether to make its at-most-one fallback with the caller's original requested scope. That later original-scope request MAY include a settled or suppressed key, but it is not a fallback caused solely by that key.

Probe coordination SHALL have the same scope as the SDK's negative-knowledge store: one SDK instance in one operating-system process or runtime node, such as one BEAM node. Within that boundary, evaluations running on different threads, tasks, or lightweight runtime processes SHALL coordinate as described above. The SDK SHALL NOT make an evaluation wait for a probe owned by another operating-system process or runtime node, and SHALL NOT acquire a lock that spans them for this coordination. Separate operating-system processes or runtime nodes MAY each make their own existence probe for the same key. The probe bound applies per SDK instance: once valid negative knowledge is retained for a key, no new request SHALL start solely for that key while the knowledge remains valid. Requests that were already in flight when the knowledge was retained, including fallbacks started by waiting evaluations after a probe settled, after their deadline expired, or after an early release, do not violate the bound.

Waiting for overlapping probes SHALL be bounded by one finite deadline per evaluation that does not depend on any probe's network timeout or retry policy. The deadline starts when the evaluation first coordinates its missing keys and covers every overlapping probe it waits for, including probes for other keys it later finds in flight. When the deadline expires, the waiting evaluation SHALL stop waiting and proceed as if no probe for that key were in flight, subject to the one-request limit, and it SHALL NOT continue to be registered as a waiter. If the probe owner ends without completing, the SDK SHALL either release the waiting evaluations to proceed the same way, or hand the probe to one waiting evaluation while the others keep waiting; a handoff SHALL NOT reset or extend any waiting evaluation's deadline. When the SDK detects that the coordination mechanism itself has failed or does not respond, waiting evaluations SHALL stop relying on it and proceed the same way. If such a failure is not detected, each evaluation's deadline still bounds its wait. A request made after a release MAY duplicate the in-flight probe. Such a request is an existence probe only for the unknown keys assigned to it when it began, including a key handed to it after the owner ended; its clean omission establishes negative knowledge for those keys under the same rules as any other probe, and for no other unknown key. Keys in its scope that had retained positive knowledge when it began follow the positive-knowledge rules below. While a probe is in flight, an evaluation that only waits SHALL NOT block any other key.

When probes for the same key overlap within one definitions generation, positive evidence SHALL win. A clean omission from a probe that was already in flight when another current-generation response returned the key SHALL NOT establish negative knowledge for it. A probe that begins after that positive response SHALL establish negative knowledge from its own clean omission under the same conditions as any other clean omission, for example after the flag is deleted. To tell whether a key was returned while a probe was in flight, the SDK MAY keep a history of returned keys in a finite-capacity store. An SDK that keeps no such history, or whose history no longer covers the probe after eviction, SHALL NOT establish negative knowledge from a probe that overlapped any other current-generation response.

After a probe settles without establishing negative knowledge, whether because the key was returned, the response was not clean, or a clean omission did not establish negative knowledge, the evaluations that waited for it SHALL be able to begin their own fallbacks concurrently. They SHALL NOT be made to wait for each other's fallbacks for the settled key. They SHALL still coordinate on any other unknown missing key they have not yet settled.

An SDK MAY also retain positive knowledge: that a current-generation remote response returned a requested key with no local definition. Positive knowledge SHALL use a finite-capacity in-memory store and SHALL be cleared under the same rules as negative knowledge, including after every successful definitions refresh. While a key's positive knowledge is retained and valid, an evaluation that needs a remote result for that key MAY make its own fallback directly instead of coordinating on an existence probe, because the key's existence is already established. Such a fallback SHALL still use the caller's original requested scope and SHALL NOT reuse another context's value or payload. A later current-generation clean omission of the key, from a fallback whose requested scope included the key and that began after the positive response, SHALL clear its positive knowledge and SHALL establish negative knowledge for the key under the same conditions as any other clean omission. Neither change applies when another current-generation response returned the key while that fallback was in flight; positive knowledge from that newer response stays retained. A fallback whose requested scope did not include the key provides no evidence about it. Evicting positive knowledge returns the key to unknown, so later evaluations coordinate on it again. Whether a fallback's clean omission counts as evidence is decided when the fallback begins: evicting the key's positive knowledge while that fallback is in flight does not by itself prevent the omission from establishing negative knowledge, as long as the SDK can still rule out a newer current-generation response that returned the key. If it can no longer rule that out, the omission SHALL NOT establish negative knowledge.

When local-only mode is true, the SDK SHALL NOT make a remote evaluation request; flags that cannot be resolved locally, including requested keys with no local definition, SHALL be absent from the snapshot. When a non-empty request-time key list is supplied, any remote evaluation request and the resulting snapshot SHALL be scoped to those keys. An internal local evaluator MAY inspect additional definitions, but values outside the requested set SHALL be dropped before the snapshot is returned.

#### Scenario: Omitted key list evaluates all available flags
- **GIVEN** flags "checkout" and "search" are available
- **WHEN** `evaluateFlags(...)` is called with the flag-key list omitted or null
- **THEN** the returned snapshot contains "checkout" and "search"

#### Scenario: Empty key list is a no-op
- **GIVEN** cached, local, and remote evaluation sources could provide flags "checkout" and "search"
- **WHEN** `evaluateFlags(...)` is called with an explicitly empty flag-key list
- **THEN** the returned snapshot contains no flags
- **AND** no cached evaluated result is consulted
- **AND** no local feature-flag evaluation is attempted
- **AND** no direct remote feature-flag evaluation request is made

#### Scenario: Remote fallback fills unresolved flags once
- **GIVEN** local evaluation resolves "local-flag" but cannot resolve "remote-flag"
- **AND** remote evaluation is enabled
- **WHEN** `evaluateFlags(...)` is called
- **THEN** at most one remote feature-flag evaluation request is made
- **AND** the snapshot contains the locally resolved "local-flag" value
- **AND** the snapshot contains the remotely resolved "remote-flag" value when remote evaluation succeeds

#### Scenario: Missing requested local definition triggers scoped remote fallback
- **GIVEN** local flag definitions are loaded and resolve "local-flag"
- **AND** the requested key "missing-local-flag" has no local definition
- **AND** no valid negative knowledge is retained for "missing-local-flag"
- **AND** remote evaluation is enabled
- **WHEN** `evaluateFlags(...)` is called with requested keys `["local-flag", "missing-local-flag"]`
- **THEN** exactly one remote feature-flag evaluation request is made using the original requested key scope
- **AND** the snapshot retains the locally resolved "local-flag" value even if the remote response differs
- **AND** the snapshot contains the remotely resolved "missing-local-flag" value when remote evaluation succeeds

#### Scenario: Clean omission bounds probes until definitions refresh
- **GIVEN** the SDK refreshes local flag definitions
- **AND** loaded local definitions do not contain requested key "deleted-flag"
- **AND** a clean remote fallback response also omits "deleted-flag"
- **WHEN** `evaluateFlags(...)` is called again for any identity requesting "deleted-flag" before a successful local-definition refresh
- **THEN** the SDK omits "deleted-flag" without another remote fallback request solely for that key

#### Scenario: Capacity eviction forgets rather than suppresses
- **GIVEN** valid missing-key knowledge for "evicted-flag" is retained
- **AND** adding another clean omission at capacity evicts "evicted-flag"
- **WHEN** a later evaluation requests "evicted-flag"
- **THEN** the evicted knowledge does not suppress a new remote fallback request

#### Scenario: Positive remote evidence clears an earlier omission
- **GIVEN** valid missing-key knowledge is retained for "previously-missing"
- **AND** a fallback caused by another unresolved key uses an original scope that also includes "previously-missing"
- **WHEN** the current-generation remote response returns "previously-missing"
- **THEN** its retained negative knowledge is removed immediately
- **AND** a later evaluation does not suppress "previously-missing" using the earlier omission

#### Scenario: Delayed omission cannot overwrite newer positive evidence
- **GIVEN** valid missing-key knowledge is retained for "previously-missing"
- **AND** two fallbacks caused by different unknown keys include "previously-missing" in their original scopes
- **WHEN** one current-generation response returns "previously-missing"
- **AND** a later response from the other request omits "previously-missing"
- **THEN** the positive response removes the retained negative knowledge
- **AND** the later omission does not reinstall it because "previously-missing" did not cause that probe

#### Scenario: Every successful definitions refresh clears omission knowledge
- **GIVEN** the SDK has retained valid missing-key knowledge for "deleted-flag"
- **WHEN** local definitions are refreshed successfully with changed definitions, an unchanged or not-modified response, or a successful shared-cache load
- **THEN** the retained missing-key knowledge is cleared
- **WHEN** the refreshed definitions still omit "deleted-flag" and no complete cached result applies
- **THEN** the next non-local-only evaluation requesting "deleted-flag" makes one remote fallback request

#### Scenario: Failed definitions refresh preserves omission knowledge
- **GIVEN** the SDK has retained valid missing-key knowledge for "deleted-flag"
- **WHEN** the next local-definition refresh fails
- **THEN** the retained missing-key knowledge remains valid
- **AND** a later evaluation omits "deleted-flag" without another remote fallback request solely for that key

#### Scenario: Refresh invalidates an in-flight probe generation
- **GIVEN** a remote existence probe for "deleted-flag" is in flight
- **WHEN** local definitions refresh successfully before that remote response completes
- **THEN** the old response does not establish negative knowledge in the new definitions generation
- **WHEN** the refreshed definitions still omit "deleted-flag" and no complete cached result applies
- **THEN** a later evaluation requesting "deleted-flag" makes one new remote fallback request

#### Scenario: Unsuccessful remote response permits retry
- **GIVEN** loaded local definitions do not contain requested key "missing-local-flag"
- **AND** the remote fallback fails, is quota limited, or reports errors while computing flags
- **WHEN** `evaluateFlags(...)` is called again for the same identity and requested scope
- **THEN** exactly one new remote fallback request is made
- **AND** a cached inconclusive response does not suppress that request

#### Scenario: Concurrent clean omissions share one existence probe
- **GIVEN** loaded local definitions do not contain requested key "deleted-flag"
- **AND** neither negative nor positive knowledge is retained for "deleted-flag"
- **AND** the clean remote response omits "deleted-flag" and establishes negative knowledge before any waiting evaluation is released
- **WHEN** multiple evaluations in the same SDK instance concurrently request "deleted-flag"
- **AND** that knowledge is still retained and valid when each waiting evaluation decides whether to fall back
- **THEN** they make one direct remote existence probe for "deleted-flag"
- **AND** every evaluation omits "deleted-flag" from its snapshot

#### Scenario: Returned key is evaluated for each distinct context
- **GIVEN** concurrent evaluations overlap on unknown key "remote-flag"
- **AND** their complete evaluation contexts differ in any evaluation-affecting input
- **AND** the shared probe returns "remote-flag" for the first context
- **WHEN** the waiting evaluation resumes and "remote-flag" still needs remote evaluation
- **THEN** it makes its own fallback for its complete evaluation context
- **AND** neither context receives the other context's value or payload

#### Scenario: Unrelated missing keys are not serialized
- **GIVEN** loaded local definitions do not contain requested keys "missing-a" and "missing-b"
- **AND** no valid negative knowledge is retained for either key
- **WHEN** separate evaluations with disjoint missing-key sets concurrently request "missing-a" and "missing-b"
- **THEN** the direct fallback for each key can begin without waiting for the other key's response

#### Scenario: Mixed missing-key scope waits for its overlap
- **GIVEN** an existence probe for "missing-a" is in flight
- **AND** a second evaluation requests both "missing-a" and "missing-b"
- **WHEN** the second evaluation coordinates its missing keys
- **THEN** it waits for the "missing-a" probe to settle before starting another direct fallback, unless its deadline expires, the probe owner ends, or coordination fails first
- **AND** any fallback it subsequently makes uses the second caller's original requested scope

#### Scenario: A stalled probe does not hold waiting evaluations indefinitely
- **GIVEN** loaded local definitions do not contain requested key "deleted-flag"
- **AND** an existence probe for "deleted-flag" is in flight and does not complete
- **WHEN** a second evaluation requests "deleted-flag"
- **THEN** it waits no longer than the SDK's finite coordination wait
- **AND** if "deleted-flag" still needs remote evaluation, it then makes its own direct fallback with its original requested scope
- **AND** it is no longer registered as waiting for the stalled probe

#### Scenario: An abandoned probe releases waiting evaluations
- **GIVEN** an evaluation is waiting for the in-flight existence probe for "deleted-flag"
- **WHEN** the evaluation that owns the probe ends without completing it
- **THEN** the waiting evaluation proceeds without waiting for the coordination wait to expire

#### Scenario: An abandoned probe may be handed to one waiter
- **GIVEN** two evaluations are waiting for the in-flight existence probe for "deleted-flag"
- **WHEN** the evaluation that owns the probe ends without completing it
- **THEN** either each waiting evaluation can make its own fallback, or one of them takes over the probe while the other keeps waiting
- **AND** no waiting evaluation waits past the deadline it had before the owner ended

#### Scenario: A released waiter's request counts only for its assigned keys
- **GIVEN** an evaluation requested "deleted-flag" and "other-flag" and waited on another evaluation's probe for "deleted-flag"
- **AND** "other-flag" was assigned to it as an unknown key, while "deleted-flag" was not
- **WHEN** its deadline expires and its own request cleanly omits both keys
- **THEN** negative knowledge may be retained for "other-flag"
- **AND** that omission does not establish negative knowledge for "deleted-flag"

#### Scenario: A failed coordinator releases its waiters
- **GIVEN** an evaluation is waiting for the in-flight existence probe for "deleted-flag"
- **WHEN** the SDK detects that the coordination mechanism has failed
- **THEN** the waiting evaluation stops waiting and makes its own fallback if "deleted-flag" still needs remote evaluation
- **AND** if the failure is not detected, the evaluation stops waiting no later than its original deadline

#### Scenario: An omission that cannot establish negative knowledge does not suppress a waiter
- **GIVEN** an evaluation is waiting for the in-flight probe for "new-flag"
- **AND** after that probe began and before it completed, another evaluation's fallback in the same definitions generation returned "new-flag"
- **AND** a second evaluation is also waiting for that probe
- **WHEN** the in-flight probe completes with a clean omission of "new-flag"
- **THEN** that omission does not suppress either waiting evaluation's fallback
- **AND** each waiting evaluation that still needs remote evaluation for "new-flag" when it decides can begin its own fallback without waiting for the other's fallback

#### Scenario: Negative knowledge cleared before a waiter decides does not suppress it
- **GIVEN** an evaluation is waiting for the in-flight probe for "new-flag"
- **AND** that probe cleanly omits "new-flag" and establishes negative knowledge
- **WHEN** another current-generation response returns "new-flag" before the waiting evaluation decides whether to fall back
- **AND** no valid negative knowledge is retained for "new-flag" when it decides
- **THEN** the earlier omission does not suppress "new-flag" for the waiting evaluation
- **AND** if "new-flag" still needs remote evaluation for its complete evaluation context, it makes its own fallback

#### Scenario: Waiters of a returned key fall back concurrently
- **GIVEN** evaluations for distinct ids "user-1", "user-2", and "user-3" overlap on unknown key "remote-flag"
- **AND** the shared probe for "user-1" returns "remote-flag"
- **WHEN** the waiting evaluations for "user-2" and "user-3" resume
- **THEN** both direct fallbacks can be in flight at the same time
- **AND** neither waits for the other's response

#### Scenario: One coordination deadline covers every overlapping key
- **GIVEN** an evaluation requests unknown keys "missing-a" and "missing-b"
- **AND** another evaluation's probe for "missing-a" is in flight
- **WHEN** the "missing-a" probe settles and the evaluation then finds a probe for "missing-b" in flight
- **THEN** it waits for "missing-b" only for the time left before its original deadline

#### Scenario: A newer returned key is not hidden by an older omission
- **GIVEN** an existence probe for "new-flag" is in flight
- **AND** a waiting evaluation's deadline expires and it makes its own fallback in the same definitions generation
- **WHEN** the newer fallback returns "new-flag"
- **AND** the older probe later completes with a clean omission of "new-flag"
- **THEN** no negative knowledge is retained for "new-flag"
- **AND** a later evaluation requesting "new-flag" is not suppressed by the older omission

#### Scenario: A probe that starts after a returned key records its omission
- **GIVEN** a current-generation response returned "retired-flag"
- **AND** no probe for "retired-flag" was in flight at that time
- **WHEN** a later probe for "retired-flag" begins and receives a clean omission
- **AND** either no other current-generation response completes while that probe is in flight, or the SDK's returned-key history shows that none of them returned "retired-flag"
- **THEN** negative knowledge for "retired-flag" is retained

#### Scenario: Waiters of an unclean probe fall back concurrently
- **GIVEN** several evaluations are waiting for the in-flight probe for "missing-flag"
- **WHEN** that probe completes with a response that reports errors while computing flags and omits "missing-flag"
- **THEN** each waiting evaluation that still needs remote evaluation for "missing-flag" can begin its own fallback without waiting for another evaluation's fallback

#### Scenario: A key with retained positive knowledge skips coordination
- **GIVEN** loaded local definitions do not contain requested key "new-flag"
- **AND** a current-generation remote response returned "new-flag" and its positive knowledge is retained
- **AND** another evaluation's fallback for "new-flag" is in flight
- **WHEN** an evaluation with a different context requests "new-flag"
- **THEN** it may make its own fallback without waiting for the in-flight fallback
- **AND** it does not reuse the other evaluation's value or payload

#### Scenario: A clean omission clears positive knowledge
- **GIVEN** positive knowledge is retained for "retired-flag"
- **WHEN** a current-generation fallback whose requested scope included "retired-flag", and that began after that knowledge was established, cleanly omits "retired-flag"
- **AND** no other current-generation response returned "retired-flag" while that fallback was in flight
- **AND** the SDK still retains enough returned-key history to rule out such a response
- **THEN** positive knowledge for "retired-flag" is cleared
- **AND** negative knowledge for "retired-flag" is retained

#### Scenario: Evicting positive knowledge during a fallback does not cancel its evidence
- **GIVEN** positive knowledge is retained for "retired-flag"
- **AND** a current-generation fallback whose requested scope includes "retired-flag" is in flight
- **WHEN** positive knowledge for "retired-flag" is evicted while that fallback is in flight
- **AND** the fallback cleanly omits "retired-flag"
- **AND** the SDK can still rule out a newer current-generation response that returned "retired-flag"
- **THEN** negative knowledge for "retired-flag" is retained

#### Scenario: A fallback for other keys does not clear positive knowledge
- **GIVEN** positive knowledge is retained for "new-flag"
- **WHEN** a current-generation fallback scoped to "other-flag" cleanly omits "new-flag"
- **THEN** positive knowledge for "new-flag" remains retained

#### Scenario: Probe coordination does not span processes or nodes
- **GIVEN** two operating-system processes or runtime nodes each run an SDK instance with loaded definitions that do not contain "deleted-flag"
- **AND** neither instance retains negative knowledge for "deleted-flag"
- **WHEN** both instances concurrently evaluate "deleted-flag"
- **THEN** each instance can begin its existence probe without waiting for the other instance's probe
- **AND** within each instance, a waiting evaluation with no other reason to fall back does not make its own request while that instance's negative knowledge for "deleted-flag" is still retained and valid

#### Scenario: Local-only evaluation omits unresolved flags
- **GIVEN** local evaluation resolves "local-flag" but cannot resolve "remote-flag"
- **WHEN** `evaluateFlags(...)` is called with local-only evaluation enabled
- **THEN** no remote feature-flag evaluation request is made
- **AND** the snapshot contains "local-flag"
- **AND** the snapshot does not contain "remote-flag"

#### Scenario: Request-time key filtering scopes evaluation
- **GIVEN** flags "checkout", "new-nav", and "search" are available
- **WHEN** `evaluateFlags(...)` is called with requested keys `["checkout", "search"]`
- **THEN** any remote request is scoped to "checkout" and "search"
- **AND** the returned snapshot contains no keys outside "checkout" and "search"

### Requirement: Point-in-time flag values and enablement

The snapshot SHALL retain a stable set of evaluated flag records. Later flag-definition refreshes, remote changes, cache updates, or separate evaluations SHALL NOT change values in an existing snapshot. The snapshot SHALL enumerate the keys it contains; key ordering is unspecified.

The snapshot SHALL provide these semantic projections, with naming and result wrappers adapted to the host language:

- enablement: enabled boolean flags and non-empty variants resolve to `true`; disabled flags resolve to `false`; missing flags resolve to `false` by default;
- value: enabled boolean flags resolve to `true`, disabled flags to `false`, multivariate flags to the variant string, and missing flags to the language's nullish sentinel;
- rich result: an SDK MAY return a structured flag object from its value accessor instead of a scalar when that object exposes the same enabled/variant semantics.

An SDK MAY let the caller supply a boolean default for missing enablement. When it does, the default SHALL apply only when the key has no value in the snapshot; a present value, including `false`, SHALL win over the default.

The snapshot SHALL retain the evaluation identity/context and available evaluation metadata needed for later access tracking and capture enrichment. Public metadata fields MAY vary by platform.

#### Scenario: Snapshot accessors project boolean and variant values
- **GIVEN** a snapshot contains boolean-enabled flag "a", boolean-disabled flag "b", and variant flag "c" with variant "blue"
- **WHEN** enablement and value accessors are called for those keys
- **THEN** "a" is enabled and has value `true`
- **AND** "b" is disabled and has value `false`
- **AND** "c" is enabled and exposes variant "blue"

#### Scenario: Missing snapshot value is distinct from disabled value
- **GIVEN** a snapshot contains disabled flag "known" and does not contain "missing"
- **WHEN** the value accessor is called for both keys
- **THEN** "known" returns `false`
- **AND** "missing" returns the platform's nullish missing value
- **AND** enablement for "missing" returns `false` unless a supported caller default overrides the missing case

#### Scenario: Existing snapshot does not change after another evaluation
- **GIVEN** a snapshot contains "checkout" with value `true`
- **AND** a later definition or remote response changes "checkout" to `false`
- **WHEN** "checkout" is read from the original snapshot
- **THEN** the original snapshot still returns `true`

### Requirement: Snapshot payload access
The snapshot SHALL retain available payloads paired with its evaluated flag records and SHALL expose a payload accessor. Reading a payload SHALL use only the snapshot and SHALL NOT issue a flag-evaluation request, mark the flag as accessed for `onlyAccessed()`, or emit `$feature_flag_called`.

Payload representation MAY follow platform convention: decoded JSON values, a host JSON document, a validated serialized JSON string, or an additional typed decoding helper are all conformant. A missing flag, absent payload, or failed optional typed decode SHALL return the platform's documented empty/nullish result and SHALL NOT make value access unsafe.

Payload presence SHALL be decided by whether the evaluation source supplied a payload, never by the payload's truthiness. A payload of `false`, `0`, an empty string, `[]`, or `{}` is a present payload and SHALL be retained and returned like any other. This holds for every evaluation source. In particular, a flag resolved from loaded local definitions SHALL keep such a payload, including when the SDK builds the snapshot by enumerating every locally evaluated flag, so that path and a per-key payload read of the same flag agree.

Serialized payloads SHALL be validated as JSON before public payload access, including accessors that return serialized strings without a typed decoding helper. Malformed, empty, or whitespace-only serialized JSON SHALL be logged and treated as an absent payload, returning the same documented empty/nullish result used for a known flag with no payload, never the malformed raw string. JavaScript and TypeScript snapshot payload getters SHALL use `null` for this case, not the unavailable-flag `undefined` sentinel. A valid serialized string representation remains permitted; this requirement does not force raw-string snapshot APIs to change their valid-payload return types. Already-decoded strings MUST NOT be decoded again. Payload failure MUST NOT discard the snapshot, the flag's evaluated value, or healthy sibling payloads, and MUST NOT add network or tracking side effects.

#### Scenario: Payload read is a silent snapshot lookup
- **GIVEN** snapshot flag "checkout" has payload `{ "copy": "new" }`
- **WHEN** the payload accessor is called for "checkout"
- **THEN** it returns the stored payload in the platform's documented representation
- **AND** no feature-flag evaluation request is made
- **AND** no `$feature_flag_called` event is emitted
- **AND** "checkout" is not added to the snapshot's accessed-key set

#### Scenario Outline: Snapshot payload reads reject malformed JSON
- **GIVEN** feature flags are supplied through <source> with these serialized payload bytes:
  | key      | value | serialized_payload_json |
  | checkout | blue  | <input>                 |
  | beta-ui  | true  | "{\"color\":\"green\"}"   |
- **WHEN** evaluate flags is called for distinct id "user-123"
- **AND** snapshot payload is read for "checkout"
- **THEN** the returned payload should be the language's no-payload value
- **AND** the raw serialized string should not be returned
- **AND** no exception should be thrown
- **AND** reading the payload should not send a feature flag network request
- **AND** no event named "$feature_flag_called" should be enqueued
- **AND** "checkout" should not be added to the snapshot's accessed-key set
- **AND** the snapshot should retain flag "checkout" with value "blue"
- **AND** the snapshot should retain the valid payload for "beta-ui" in the platform's documented representation

**Examples:**
  | source            | input     |
  | local evaluation  | "{broken" |
  | local evaluation  | ""        |
  | local evaluation  | "   "     |
  | remote evaluation | "{broken" |
  | remote evaluation | ""        |
  | remote evaluation | "   "     |

#### Scenario Outline: Snapshot payload reads preserve falsy payloads
- **GIVEN** feature flags are supplied through <source> with these payloads:
  | key      | value | payload_json        |
  | checkout | blue  | <payload>           |
  | beta-ui  | true  | {"color":"green"}   |
- **WHEN** evaluate flags is called for distinct id "user-123"
- **AND** snapshot payload is read for "checkout"
- **THEN** the returned payload should represent JSON <payload> in the platform's documented representation
- **AND** the language's no-payload value should not be returned for "checkout"
- **AND** reading the payload should not send a feature flag network request
- **AND** the snapshot should retain the payload for "beta-ui" in the platform's documented representation

**Examples:**
  | source            | payload |
  | local evaluation  | false   |
  | local evaluation  | 0       |
  | local evaluation  | []      |
  | local evaluation  | {}      |
  | remote evaluation | false   |
  | remote evaluation | 0       |
  | remote evaluation | []      |
  | remote evaluation | {}      |

### Requirement: Snapshot evaluation runtime access

A server SDK that loads local flag definitions MAY expose the flag evaluation runtime on the snapshot. It lets a caller choose which flags to forward to a client, for example when bootstrapping a browser SDK from a server request. An SDK that exposes the evaluation runtime SHALL expose it as a runtime criterion on its in-memory snapshot filter (for example `only(filter)` with an `evaluationRuntimes` field, alongside the explicit-key filter) and SHALL follow the rules below. The filter is the only surface for the runtime; this spec defines no per-key accessor.

The criterion SHALL match a flag on the evaluation runtime its loaded local definition reports in the `evaluation_runtime` field (`"all"`, `"client"` or `"server"`), exactly as `/local_evaluation` reports it. The filtered snapshot SHALL keep a flag only when that runtime is one of the requested values. When the filter also carries explicit keys, a flag SHALL satisfy every criterion set.

The runtime SHALL come from the local definition for every snapshot flag that has one, whether the flag's value resolved locally or was filled from a `/flags` (or equivalent) fallback. A flag that fell back to remote evaluation keeps the runtime of its local definition; the remote value does not erase it.

A flag's runtime is unknown when its loaded definition does not report the field or when the flag has no loaded local definition, because `/flags` does not report the runtime. A flag with an unknown runtime SHALL NOT match any runtime criterion. The SDK SHALL NOT substitute a default such as `"all"`; unknown is not client-safe. Callers that want to keep such flags filter by explicit key.

Outside the filter, the SDK SHALL NOT filter, reorder or drop snapshot flags based on the runtime; which runtimes are safe to forward is the caller's decision.

Filtering by runtime follows the in-memory filtering rules: it SHALL use only the snapshot and SHALL NOT issue a flag-evaluation request, mark any flag as accessed for `onlyAccessed()`, or emit `$feature_flag_called`.

#### Scenario: Runtime filter is a silent lookup of the local definition (@evaluation_runtime_capable)
- **GIVEN** local feature flag definitions resolve "client-flag" for distinct id "user-123" as true
- **AND** the local feature flag definition for "client-flag" reports evaluation runtime "client"
- **AND** local feature flag definitions resolve "legacy-flag" for distinct id "user-123" as true
- **AND** the local feature flag definition for "legacy-flag" reports no evaluation runtime
- **WHEN** evaluate flags is called for distinct id "user-123"
- **AND** the snapshot is filtered to evaluation runtime "client"
- **THEN** the filtered snapshot should contain "client-flag" with value true
- **AND** the filtered snapshot should not contain "legacy-flag"
- **AND** no remote feature flag evaluation request should have been sent
- **AND** no event named "$feature_flag_called" should be enqueued
- **AND** snapshot only accessed should return no flags

#### Scenario: Remote fallback keeps the local definition's runtime (@evaluation_runtime_capable)
- **GIVEN** local feature flag definitions cannot resolve "gated-flag" for distinct id "user-123"
- **AND** the local feature flag definition for "gated-flag" reports evaluation runtime "all"
- **AND** remote feature flag evaluation for distinct id "user-123" returns:
  | key        | value |
  | gated-flag | true  |
- **WHEN** evaluate flags is called for distinct id "user-123"
- **AND** the snapshot is filtered to evaluation runtime "all"
- **THEN** the snapshot should contain "gated-flag" with value true
- **AND** the filtered snapshot should contain "gated-flag" with value true

#### Scenario: Flag without a local definition never matches a runtime (@evaluation_runtime_capable)
- **GIVEN** no local feature flag definition is loaded for "remote-only-flag"
- **AND** remote feature flag evaluation for distinct id "user-123" returns:
  | key              | value |
  | remote-only-flag | true  |
- **WHEN** evaluate flags is called for distinct id "user-123"
- **AND** the snapshot is filtered to evaluation runtimes "client", "all" and "server"
- **THEN** the snapshot should contain "remote-only-flag" with value true
- **AND** the filtered snapshot should not contain "remote-only-flag"

#### Scenario: Runtime filter keeps the requested runtimes and drops unknown ones (@evaluation_runtime_capable)
- **GIVEN** a snapshot contains "client-flag" with evaluation runtime "client", "all-flag" with evaluation runtime "all", "server-flag" with evaluation runtime "server", and "legacy-flag" with no evaluation runtime
- **WHEN** the snapshot is filtered to evaluation runtimes "client" and "all"
- **THEN** the filtered snapshot contains "client-flag" and "all-flag"
- **AND** it does not contain "server-flag" or "legacy-flag"
- **AND** no feature-flag evaluation request is made
- **AND** no `$feature_flag_called` event is emitted
- **AND** the parent snapshot's accessed-key set is unchanged

### Requirement: Lazy feature-flag access tracking

Creating a `FeatureFlagEvaluations` snapshot SHALL NOT by itself emit `$feature_flag_called`, because evaluation does not prove that application code used a flag. Calling the snapshot's enablement or value accessor SHALL mark that key as accessed. Unless the read's feature flag event decision is `false`, it SHALL also route `$feature_flag_called` through the SDK's normal feature-flag-called dedupe tracker using the snapshot's canonical value and retained evaluation context. The snapshot feature flag event control defines that decision and what a read does when it is `false`.

Repeated enablement/value reads for the same identity, group context, key, and canonical value SHALL follow the existing tracker dedupe contract rather than emit one event per accessor call. On an original evaluation snapshot, reading a key absent from the evaluated set SHALL be treated as an attempted access and, when a distinct id is available and the read's feature flag event decision is `true`, SHALL report the `flag_missing` error through the normal event metadata, except where the next paragraph replaces it with `local_evaluation_inconclusive`. Ancillary event metadata and the null/false response sentinel for a missing flag MAY vary by platform.

When the key read on an original evaluation snapshot is unresolved, as defined in "Snapshot unresolved flag reporting", an SDK that evaluates flags locally SHOULD report the `local_evaluation_inconclusive` error in place of the `flag_missing` error, whether or not it exposes unresolved flags; an SDK that exposes unresolved flags SHALL. Any other error reported for the same read, such as a response-level error, is unchanged. The returned enablement/value still follows the missing-key contract.

Filtered snapshots returned by `only(...)` / `onlyAccessed()` are intended to scope capture enrichment rather than support further branching. When a key was present in the original evaluation but excluded from a filtered snapshot, the SDK MAY suppress a missing-key event instead of reporting `flag_missing`; the excluded key is not evidence that the flag was absent from the evaluation.

#### Scenario: Evaluation emits no exposure until a flag is used
- **WHEN** `evaluateFlags(...)` returns a snapshot and no value accessor is called
- **THEN** no `$feature_flag_called` event is emitted
- **WHEN** `isEnabled("checkout")` is then called on the snapshot
- **THEN** one deduped `$feature_flag_called` attempt is made for "checkout" using the snapshot's value and evaluation context

#### Scenario: Boolean and value access share exposure dedupe
- **GIVEN** snapshot flag "checkout" has variant "blue"
- **WHEN** `isEnabled("checkout")`, `getFlag("checkout")`, and `isEnabled("checkout")` are called
- **THEN** exposure tracking uses canonical response "blue" for each access
- **AND** the normal feature-flag-called tracker deduplicates the repeated accesses

#### Scenario: Missing-key access on an original snapshot reports a missing flag
- **GIVEN** an original evaluation snapshot with a resolvable distinct id does not contain "typo-flag"
- **WHEN** the enablement or value accessor is called for "typo-flag"
- **THEN** the returned enablement/value follows the missing-key contract
- **AND** `$feature_flag_called` metadata identifies "typo-flag" as `flag_missing`

#### Scenario: Reading a flag the remote fallback resolved reports no inconclusive error (@unresolved_flags_capable)
- **GIVEN** the local feature flag definition for "checkout" has experience continuity enabled
- **AND** remote feature flag evaluation for distinct id "user-123" returns:
  | key      | value |
  | checkout | true  |
- **WHEN** evaluate flags is called for distinct id "user-123"
- **AND** snapshot enablement is read for "checkout"
- **THEN** the returned enabled value for "checkout" should be true
- **AND** a "$feature_flag_called" event should be enqueued for flag "checkout" with value "true"
- **AND** the "$feature_flag_called" event for flag "checkout" should not report error "local_evaluation_inconclusive"
- **AND** the "$feature_flag_called" event for flag "checkout" should not report error "flag_missing"

#### Scenario: Reading an unresolved flag reports an inconclusive local evaluation (@unresolved_flags_capable)
- **GIVEN** the local feature flag definition for "checkout" has experience continuity enabled
- **WHEN** evaluate flags is called for distinct id "user-123" with local-only evaluation enabled
- **AND** snapshot enablement is read for "checkout"
- **THEN** the returned enabled value for "checkout" should be false
- **AND** the "$feature_flag_called" event for flag "checkout" should report error "local_evaluation_inconclusive"
- **AND** the "$feature_flag_called" event for flag "checkout" should not report error "flag_missing"

### Requirement: Snapshot feature flag event control

The snapshot's enablement and value accessors, including a value accessor that returns a rich result object, SHALL accept an optional per-read feature flag event option. The option SHALL be named `sendFeatureFlagEvents`, adapted to platform casing (for example `send_feature_flag_events`), and passed in the platform's idiomatic optional-argument form. It has the meaning of the per-call option on the server SDK's single-flag getters: `true` sends `$feature_flag_called` for the read and `false` suppresses it. The payload accessor, key enumeration and in-memory filters SHALL NOT take the option, because they never report `$feature_flag_called`.

For each enablement or value read, the SDK SHALL decide whether to send `$feature_flag_called` in this order, which is the order the single-flag getters use:

1. the per-read option, when the caller supplies it;
2. otherwise the SDK's client-level feature flag event default, when the SDK has one;
3. otherwise `true`.

`evaluateFlags(...)` SHALL NOT take a per-snapshot feature flag event option. One snapshot serves reads that need exposure events and reads that do not, so the choice belongs to each read.

When the decision is `true`, the read follows the lazy access tracking rules unchanged. When the decision is `false`, the read:

- SHALL NOT emit `$feature_flag_called`, including the `flag_missing` event for a key absent from an original snapshot;
- SHALL NOT consult or update the feature-flag-called dedupe tracker, so a later read of the same key whose decision is `true`, on the snapshot or through a single-flag getter, still emits;
- SHALL still mark the key as accessed for `onlyAccessed()`, because access scopes capture enrichment and is separate from exposure reporting.

The option SHALL NOT change the returned value, cause evaluation or network I/O, or change the records the snapshot retains.

A scenario in this specification that sets neither the per-read option nor a client-level default describes reads whose decision is `true`.

#### Scenario: Client-level default off silences snapshot reads (@server @requires:flag_event_default)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with its client-level feature flag event default disabled and a flush threshold larger than the exposure count
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true and "checkout" as variant "control"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement accessor is called for "beta-ui" and its value accessor for "checkout", without the per-read option
- **THEN** the caller-visible semantic results are true and "control", in that order
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Per-read option overrides a disabled client-level default (@server @requires:flag_event_default)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with its client-level feature flag event default disabled and a flush threshold larger than the exposure count
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true, "checkout" as variant "control", and "search" as false
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement accessor is called for "beta-ui" and its value accessor for "checkout", each with the per-read option `true`
- **AND** its value accessor is called for "search" without the per-read option
- **THEN** the caller-visible semantic results are true, "control", and false, in that order
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly two delivered events are named "$feature_flag_called" and carry distinct id "snapshot-user"
- **AND** exactly one exposure identifies "beta-ui" with canonical response true
- **AND** exactly one exposure identifies "checkout" with canonical response "control"
- **AND** no exposure identifies "search"

#### Scenario: Per-read option silences one read on a default-on client (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with a flush threshold larger than the exposure count and no client-level feature flag event setting
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true and "checkout" as variant "control"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement accessor is called for "beta-ui" with the per-read option `false`
- **AND** its value accessor is called for "checkout" without the per-read option
- **THEN** the caller-visible semantic results are true and "control", in that order
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly one delivered "$feature_flag_called" event identifies "checkout" with canonical response "control" and distinct id "snapshot-user"
- **AND** no exposure identifies "beta-ui"

#### Scenario: Per-read option overrides an enabled client-level default (@server @requires:flag_event_default)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with its client-level feature flag event default explicitly enabled and a flush threshold larger than the exposure count
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true and "checkout" as variant "control"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement accessor is called for "beta-ui" with the per-read option `false`
- **AND** its value accessor is called for "checkout" without the per-read option
- **THEN** the caller-visible semantic results are true and "control", in that order
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly one delivered "$feature_flag_called" event identifies "checkout" with canonical response "control" and distinct id "snapshot-user"
- **AND** no exposure identifies "beta-ui"

#### Scenario: Suppressed read leaves exposure dedupe untouched (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with a flush threshold larger than the exposure count and no client-level feature flag event setting
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement accessor is called for "beta-ui" with the per-read option `false`
- **AND** its value and enablement accessors are then called in order for "beta-ui" without the per-read option
- **THEN** the three caller-visible semantic results are true
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly one delivered "$feature_flag_called" event identifies "beta-ui" with canonical response true and distinct id "snapshot-user"

#### Scenario: Suppressed snapshot read leaves the single-flag getter's exposure intact (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with a flush threshold larger than the exposure count and no client-level feature flag event setting
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement accessor is called for "beta-ui" with the per-read option `false`
- **AND** the SDK's single-flag value getter is then called for "beta-ui" and "snapshot-user" without the per-call option
- **THEN** both caller-visible semantic results are true
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one delivered "$feature_flag_called" event identifies "beta-ui" with canonical response true and distinct id "snapshot-user"

#### Scenario: Suppressed reads still count for only accessed (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with a flush threshold larger than the exposure count and no client-level feature flag event setting
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true, "checkout" as variant "control", and "search" as false
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement accessor is called for "beta-ui" and its value accessor for "search", each with the per-read option `false`
- **AND** its accessed-key filter is called and the filtered keys are enumerated
- **THEN** the enablement and value results are true and false, in that order
- **AND** the accessed-filter key set is exactly "beta-ui" and "search"
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Missing-key read with the option disabled reports no missing flag (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with a flush threshold larger than the exposure count and no client-level feature flag event setting
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true and omits "missing"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement and value accessors are called for "missing", each with the per-read option `false`
- **THEN** "missing" returns false enablement and the platform's native nullish missing value
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called", including flag_missing metadata

### Requirement: Reuse snapshot for capture enrichment

The server SDK SHALL allow a `FeatureFlagEvaluations` snapshot to be supplied to `capture(...)` (field name and call shape per platform convention). Capture SHALL attach the exact values retained in that snapshot as `$feature/<key>` properties without evaluating flags again. Enabled keys SHALL be represented in `$active_feature_flags`; an SDK MAY omit that property when no retained flag is enabled.

By default, capture SHALL attach all flags retained by the supplied snapshot. A caller MAY pass a filtered snapshot to attach a deliberate subset. When the SDK also retains a deprecated capture-time option that fetches feature flags, the supplied snapshot SHALL take precedence so capture does not discard the exact values on which the application branched or make another evaluation request.

#### Scenario: Capture uses the exact snapshot decision without reevaluation
- **GIVEN** a snapshot contains "checkout" with variant "blue" and "new-nav" with value `false`
- **AND** application code branches on that snapshot
- **AND** a later remote evaluation would return different values
- **WHEN** an event is captured with the snapshot
- **THEN** the event has `$feature/checkout` equal to "blue"
- **AND** the event has `$feature/new-nav` equal to `false`
- **AND** `$active_feature_flags` contains "checkout" and not "new-nav"
- **AND** capture makes no feature-flag evaluation request

### Requirement: In-memory snapshot filtering

The snapshot SHALL support an in-memory explicit-key filter (`only(keys)` or equivalent) and an accessed-key filter (`onlyAccessed()` or equivalent). These filters SHALL NOT perform evaluation or network I/O and SHALL return filtered snapshots suitable for capture.

The explicit-key filter SHALL retain only requested keys present in the source snapshot. Unknown requested keys SHALL be dropped and SHALL produce a diagnostic warning when the platform exposes SDK logging.

The accessed-key filter SHALL retain only present flags whose enablement or value accessor was called before filtering. Payload-only reads SHALL NOT count. Calling the accessed-key filter before any value/enablement access SHALL return an empty snapshot; this order-dependent behavior SHALL NOT silently fall back to all flags. A filtered snapshot's subsequent access bookkeeping SHALL NOT mutate the parent snapshot's accessed-key set.

Request-time key filtering and in-memory filtering are distinct: request-time filtering reduces evaluation/server work before snapshot creation, while these filters only reduce what an existing snapshot later exposes to capture.

#### Scenario: Accessed filter before branching is empty
- **GIVEN** a snapshot contains flags "a" and "b"
- **WHEN** `onlyAccessed()` is called before either flag's enablement or value is read
- **THEN** the returned filtered snapshot contains no flags

#### Scenario: Accessed filter contains only value-accessed flags
- **GIVEN** a snapshot contains flags "a", "b", and "c"
- **WHEN** enablement is read for "a"
- **AND** value is read for "c"
- **AND** only the payload is read for "b"
- **THEN** `onlyAccessed()` returns a snapshot containing "a" and "c"
- **AND** it does not contain "b"

#### Scenario: Explicit in-memory filter does not reduce completed evaluation work
- **GIVEN** a completed snapshot contains flags "a", "b", and "c"
- **WHEN** `only(["a", "missing"])` is called
- **THEN** the filtered snapshot contains only "a"
- **AND** "missing" is dropped with a diagnostic when logging is available
- **AND** no evaluation or network request occurs

### Requirement: Safe empty and partial snapshots

When neither an explicit nor request-context distinct id can be resolved, `evaluateFlags(...)` SHALL return an empty/no-op snapshot, SHALL NOT make a remote feature-flag evaluation request, and SHALL NOT emit `$feature_flag_called` when accessors are called on that snapshot. The SDK MAY additionally warn or return an idiomatic error alongside the snapshot.

A disabled SDK SHALL return an empty/no-op snapshot. If local or remote evaluation fails after one or more flag records were successfully resolved, the SDK SHALL retain those records in the returned snapshot; if no record was resolved, it SHALL return an empty snapshot. The host language MAY surface an idiomatic error alongside that partial or empty result. Accessing any returned snapshot SHALL remain safe. Local-only and remote failures SHALL NOT cause an accessor to initiate a new evaluation.

#### Scenario: Missing identity returns a no-op snapshot
- **GIVEN** no explicit distinct id is supplied
- **AND** request context has no distinct id
- **WHEN** `evaluateFlags(...)` is called
- **THEN** the returned snapshot is empty
- **AND** no remote feature-flag evaluation request is made
- **AND** reading a key from the snapshot emits no `$feature_flag_called` event

#### Scenario: Remote failure preserves local results
- **GIVEN** local evaluation resolves "local-flag"
- **AND** the remote fallback fails
- **WHEN** `evaluateFlags(...)` returns normally or alongside an idiomatic error
- **THEN** any returned snapshot retains "local-flag"
- **AND** reading that snapshot does not retry remote evaluation

### Requirement: Observable remote snapshot reads and exposure delivery

A server SDK SHALL allow remote evaluation and public snapshot access to be observed through caller-visible getter results, feature-flag evaluation requests, and events delivered to the configured ingestion service. Reading multiple flags from one returned snapshot SHALL preserve the existing projection and lazy-tracking contracts and SHALL NOT perform additional evaluation requests. Explicit public flush SHALL make resulting exposure delivery observable.

Public results SHALL be compared by their canonical semantics using the SDK's documented public methods or fields. Scalar value accessors and rich result objects SHALL preserve the same enabled/boolean/variant distinctions without requiring identical language-specific member names. Payload reads SHALL preserve the documented decoded or serialized JSON representation, including JSON-looking string payloads. Key enumeration SHALL remain silent and SHALL NOT initiate evaluation. Explicit-key filtering SHALL invoke the existing in-memory filtering contract: retain only requested keys present in the source snapshot, drop unknown keys with the documented diagnostic where logging is available, preserve the original snapshot, and add neither evaluation requests nor exposure by itself. Accessed-key filtering SHALL retain only present flags accessed through value/enablement reads, including disabled flags, and SHALL remain empty before such reads. Payload reads, key enumeration, and filtering SHALL NOT count as value access; child access bookkeeping SHALL NOT mutate the parent's selection. Where a public enablement accessor supports caller defaults, those defaults SHALL apply only to a missing flag and SHALL NOT override a present value or replace the canonical tracking response. Missing identity, a publicly disabled SDK, and a failed remote evaluation with no locally resolved flags SHALL preserve safe empty snapshot access under the existing safe-empty and tracking contracts.

#### Scenario: Remote snapshot reads share one evaluation and deduplicate exposure (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with a flush threshold larger than the exposure count
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true and "checkout" as variant "control"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement and value accessors are called for "beta-ui"
- **AND** its value, enablement, and value accessors are called in order for "checkout"
- **THEN** the five caller-visible semantic results are true, true, "control", true, and "control", in that order
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly two delivered events are named "$feature_flag_called" and carry distinct id "snapshot-user"
- **AND** exactly one exposure identifies "beta-ui" with canonical response true
- **AND** exactly one exposure identifies "checkout" with canonical response "control"

#### Scenario: Remote snapshot projections distinguish disabled variant and missing flags (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** the SDK is initialized with a flush threshold larger than the exposure count
- **AND** remote evaluation for distinct id "snapshot-user" returns "disabled" as false and "checkout" as variant "control", and omits "missing"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's enablement and value accessors are called for "disabled", "checkout", and "missing"
- **THEN** "disabled" returns false for both projections
- **AND** "checkout" returns true enablement and value "control"
- **AND** "missing" returns false enablement and the platform's native nullish missing value
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly three delivered events are named "$feature_flag_called" and carry distinct id "snapshot-user"
- **AND** exactly one exposure identifies "disabled" with canonical response false
- **AND** exactly one exposure identifies "checkout" with canonical response "control"
- **AND** exactly one exposure identifies "missing" with metadata indicating flag_missing
- **AND** the missing-key response follows the platform's documented sentinel

#### Scenario: Remote evaluation without snapshot reads delivers no exposure (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "checkout" as variant "control"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** no snapshot accessor is called
- **AND** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Remote snapshot payload reads are silent and retain JSON semantics (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "checkout" as variant "control" with payload {"copy":"new","enabled":false,"attempt":0,"context":{"codes":[1,2],"success":false}}
- **AND** it returns "no-payload" as true without a payload, and omits "missing"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's payload accessor is called twice for "checkout", once for "no-payload", and once for "missing"
- **THEN** both "checkout" reads return that payload in the platform's documented valid JSON representation
- **AND** the false, zero, nested object, and array values retain their JSON semantics
- **AND** the "no-payload" and "missing" reads return the platform's documented empty payload result
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario Outline: Remote scalar payload reads preserve type and decoding boundaries (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "checkout" with payload represented by JSON <payload>
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's payload accessor is called for "checkout"
- **THEN** the public payload represents JSON <payload> using the platform's documented representation
- **AND** the payload is not coerced by truthiness or decoded beyond that representation
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called"

**Examples:**
| payload |
| false |
| 0 |
| null |
| "hello" |
| "{\"copy\":\"new\"}" |

#### Scenario: Independent compound requests evaluate their own identity and group context (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct ids "snapshot-user-a" and "snapshot-user-b" returns "checkout" as variant "control"
- **WHEN** the public evaluation method is called for "snapshot-user-a" with group {"organization":"org-a"}
- **AND** "checkout" is read through the returned snapshot's value accessor
- **AND** the public evaluation method is called for "snapshot-user-b" with group {"organization":"org-b"}
- **AND** "checkout" is read through that request's snapshot value accessor
- **THEN** both results expose "control" from their respective evaluations
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly two remote evaluation requests have been received, one for each supplied identity and group context
- **AND** exactly two delivered "$feature_flag_called" events identify "checkout" with canonical response "control"
- **AND** one exposure retains "snapshot-user-a" and group {"organization":"org-a"}
- **AND** the other exposure retains "snapshot-user-b" and group {"organization":"org-b"}

#### Scenario: Compound evaluation forwards explicit context into remote requests and exposure (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true
- **WHEN** the public evaluation method is called with that identity, group {"organization":"acme"}, person properties {"plan":"free","retryable":false,"attempt":0,"context":{"codes":[1,2]}}, group properties {"organization":{"tier":"team","active":false}}, remote fallback enabled, and GeoIP disabled
- **AND** the returned snapshot's value accessor is called for "beta-ui"
- **THEN** the caller-visible semantic value is true
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received with the supplied identity and group context
- **AND** the provided person/group property values and GeoIP choice are preserved in that request
- **AND** SDK-added contextual properties do not overwrite supplied values
- **AND** exactly one delivered "$feature_flag_called" event identifies "beta-ui" with canonical response true, distinct id "snapshot-user", and group {"organization":"acme"}

#### Scenario: Request-time key scope and public enumeration preserve silent reads (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation can return "beta-ui", "checkout", and "search"
- **AND** "checkout" has payload {"copy":"new"}
- **WHEN** the public evaluation method is called for "snapshot-user" with requested keys ["beta-ui","checkout"] and remote fallback enabled
- **AND** the returned snapshot's public keys are enumerated
- **AND** its payload accessor is called for "checkout"
- **THEN** the enumerated key set is exactly "beta-ui" and "checkout", with ordering unspecified
- **AND** the payload represents JSON {"copy":"new"} using the platform's documented representation
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received with exactly the requested key scope
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Explicit empty request-time keys produce no remote traffic or exposure (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation could return "checkout" as variant "control"
- **WHEN** the public evaluation method is called for "snapshot-user" with an explicitly empty requested key list
- **AND** the returned snapshot's public keys are enumerated
- **THEN** the caller observes an empty key set
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** no remote feature-flag evaluation request has been received
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Explicit-key filters preserve the original snapshot and remain silent (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true, "checkout" as variant "control" with payload {"copy":"new"}, and "search" as false
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's original keys and "checkout" payload are read through public accessors
- **AND** its public explicit-key filter is called with ["checkout","checkout","missing"]
- **AND** the filtered snapshot's keys and "checkout" payload are read through public accessors
- **AND** the original snapshot's public explicit-key filter is called with an empty key list and that child's keys are enumerated
- **AND** the original snapshot's keys and "checkout" payload are read again
- **THEN** the original key set is "beta-ui", "checkout", and "search" before and after filtering, with ordering unspecified
- **AND** the first filtered key set contains "checkout" exactly once and omits "missing"
- **AND** the empty filter's key set is empty
- **AND** every "checkout" payload read represents JSON {"copy":"new"} using the platform's documented representation
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Filtered value reads retain decisions and share normal exposure dedupe (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true and "checkout" as variant "control" with payload {"copy":"new"}
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** its public explicit-key filter is called with ["checkout"]
- **AND** the filtered snapshot's keys, "checkout" enablement, value, and payload are read
- **AND** the original snapshot's values for "checkout" and "beta-ui" and its keys are read
- **THEN** the filtered key set is exactly "checkout"
- **AND** the filtered enablement is true and its canonical value is "control"
- **AND** its payload represents JSON {"copy":"new"} using the platform's documented representation
- **AND** the original canonical values remain "control" and true, and its key set remains "beta-ui" and "checkout"
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly two delivered "$feature_flag_called" events carry distinct id "snapshot-user"
- **AND** exactly one exposure identifies "checkout" with canonical response "control"
- **AND** exactly one exposure identifies "beta-ui" with canonical response true

#### Scenario: Accessed-key filtering before value use is empty and silent (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true and "checkout" as variant "control" with payload {"copy":"new"}
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** its accessed-key filter is called before any read and that child's keys are enumerated
- **AND** the original snapshot's "checkout" payload and keys are read through public accessors
- **AND** the original snapshot's accessed-key filter is called again and that child's keys are enumerated
- **THEN** both accessed-filter key sets are empty
- **AND** the original snapshot still contains "beta-ui" and "checkout"
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Accessed-key filtering selects used flags without child-to-parent leakage (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true, "search" as false, and "checkout" as variant "control" with payload {"copy":"new"}, and omits "missing"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the original snapshot's "checkout" payload and keys are read
- **AND** its enablement accessor is called for "beta-ui" and its value accessor is called for "search" and "missing"
- **AND** its accessed-key filter is called and the filtered keys are enumerated
- **AND** a separate public explicit-key child containing "checkout" is created from the original snapshot
- **AND** that child's value accessor is called for "checkout"
- **AND** that child's accessed-key filter is called and its filtered keys are enumerated
- **AND** the original snapshot's accessed-key filter is called again and its filtered keys are enumerated
- **THEN** the parent's accessed-filter key set is exactly "beta-ui" and "search" before and after the child read
- **AND** the child's accessed-filter key set is exactly "checkout"
- **AND** payload-only "checkout" is not selected on the parent, and unknown "missing" is not selected in any accessed-filter result
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly four delivered "$feature_flag_called" events carry distinct id "snapshot-user"
- **AND** one exposure identifies "beta-ui" with canonical response true, one identifies "search" with response false, and one identifies "checkout" with response "control"
- **AND** one exposure identifies "missing" with metadata indicating flag_missing and the platform's documented missing response sentinel

#### Scenario: Supported caller defaults affect only missing enablement (@server @snapshot_default_capable)
- **GIVEN** a fresh isolated server SDK and mock ingestion service whose public snapshot enablement accessor supports caller defaults
- **AND** remote evaluation for distinct id "snapshot-user" returns "beta-ui" as true, "disabled" as false, and "checkout" as variant "control", and omits "missing"
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** "missing" enablement is read with the default omitted, explicitly false, and explicitly true
- **AND** "disabled" enablement is read with default true
- **AND** "beta-ui" and "checkout" enablement are read with default false
- **AND** the snapshot's value accessor is called for "missing"
- **THEN** the missing enablement results are false, false, and true in that order
- **AND** disabled enablement remains false and the enabled boolean/variant results remain true
- **AND** the missing value result remains the platform's native nullish sentinel
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user"
- **AND** exactly four delivered "$feature_flag_called" events identify that caller, one per accessed key
- **AND** the present flag exposures use canonical responses true, false, and "control"
- **AND** the missing-key exposure indicates flag_missing and uses the canonical missing response sentinel rather than the caller's true default

#### Scenario: Missing evaluation identity returns safe empty results without traffic (@server)
- **GIVEN** a fresh isolated server SDK and mock ingestion service with no request-context identity
- **WHEN** the public evaluation method is called without a distinct id
- **AND** the returned snapshot's keys, "checkout" enablement, value, and payload are read
- **AND** its explicit-key filter for ["checkout"] and accessed-key filter are called and their keys are enumerated
- **THEN** all observed key sets are empty
- **AND** enablement is false and value/payload use the platform's documented missing results
- **AND** no public evaluation, getter, or filter throws or rejects to the caller
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** no remote feature-flag evaluation request has been received
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Disabled SDK evaluation returns safe empty results without traffic (@server)
- **GIVEN** a fresh isolated server SDK publicly configured as disabled and a mock ingestion service
- **WHEN** the public evaluation method is called for "snapshot-user"
- **AND** the returned snapshot's keys, "checkout" enablement, value, and payload are read
- **AND** its explicit-key filter for ["checkout"] and accessed-key filter are called and their keys are enumerated
- **THEN** all observed key sets are empty
- **AND** enablement is false and value/payload use the platform's documented missing results
- **AND** no public evaluation, getter, or filter throws or rejects to the caller
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** no remote feature-flag evaluation request has been received
- **AND** no delivered event is named "$feature_flag_called"

#### Scenario: Failed remote evaluation retains safe reads without accessor retries (@server)
- **GIVEN** a fresh isolated server SDK with no loaded local definitions or evaluated results and a mock ingestion service
- **AND** feature-flag request retries are disabled through public SDK configuration
- **AND** the remote feature-flag evaluation service responds with HTTP 503
- **WHEN** the public evaluation method is called for "snapshot-user" with remote fallback enabled
- **AND** the returned snapshot's keys, "checkout" enablement, value, and payload are read
- **AND** its explicit-key filter for ["checkout"] and accessed-key filter are called and their keys are enumerated
- **THEN** all observed key sets are empty
- **AND** enablement is false and value/payload use the platform's documented missing results
- **AND** the SDK does not throw or reject to the caller; an idiomatic error returned alongside the safe snapshot remains permitted where documented
- **WHEN** the SDK is explicitly flushed through its public method
- **THEN** exactly one remote evaluation request has been received for "snapshot-user" and the mock served the HTTP 503 response
- **AND** the getters and filters made no additional evaluation request
- **AND** exactly one delivered "$feature_flag_called" event identifies "checkout" for "snapshot-user", carries flag_missing metadata, and uses the documented missing response sentinel

### Requirement: Snapshot unresolved flag reporting

A server SDK that loads local flag definitions MAY expose the unresolved flags of a snapshot. It lets a caller detect a flag that exists but has no value, which is otherwise indistinguishable from a flag that does not exist. An SDK that exposes unresolved flags SHALL follow the rules below.

A flag is unresolved when it has a loaded local definition, is inside the requested key scope, local evaluation for it was inconclusive, and the snapshot holds no value for it. When the call is unscoped, every loaded definition is in scope. A definition outside the requested scope that the evaluator inspects only to resolve a dependency is not in scope.

A flag that a remote `/flags` (or equivalent) fallback resolved is not unresolved. A flag that has no value because the fallback failed or did not return it is unresolved. A key with no loaded local definition is never unresolved; it remains a missing flag. An inactive flag of a config version that the SDK evaluates resolves locally and is never unresolved: a config version 1 flag resolves to `false`, and a config version 2 flag to the `flag_disabled` record of `flag-rules-v2-local-evaluation`. An inactive flag whose `filters.version` the SDK does not evaluate is unresolved with `unsupported_definition`, as "The config version selects the evaluator" in `local-feature-flag-evaluator` defines: the SDK cannot know what `active` means in that version.

The snapshot SHALL expose each unresolved key with a reason (member name and shape per platform convention). The reason SHALL be one of the values below, chosen by what the caller can do about it. The reason describes the flag's own definition and the call that evaluated it, not a dependency's.

- `experience_continuity`: the flag's config version 1 definition has experience continuity enabled. Local evaluation never resolves it; the fix is to change the flag. A definition of another config version never has this reason: the flags service evaluates a config version 2 flag without experience continuity, and an SDK cannot read a definition of a version it does not evaluate.
- `unsupported_definition`: the flag's definition uses something the local evaluator does not support, such as a static cohort, an unrecognized operator, a malformed value, a dependency with no loaded definition, or a circular dependency. The fix is to change the flag or upgrade the SDK.
- `missing_context`: the evaluation lacks context that the flag needs. The call did not supply a property, group property or device id the flag needs, or supplied it in a form the evaluator cannot use; the fix is to pass it. Or a config version 2 flag reads a date that needs the project's timezone and the SDK does not know it, as "Dates are read in the project's timezone" in `flag-rules-v2-local-evaluation` defines; the fix is a flags service that sends the timezone in the definitions feed, or a runtime that resolves its name. A missing or unusable group key is a `missing_context` cause only for a flag whose holdout needs it, as the local evaluator spec defines. Otherwise a condition that needs a missing or unusable group key does not match, and the flag is not unresolved for that reason.
- `unresolved_dependency`: a flag the definition depends on has a loaded definition but was unresolved. The dependency's own entry carries its reason when the dependency is in the requested scope.

When more than one cause applies to a flag, the SDK SHALL report the first applicable reason in this order: `experience_continuity`, `unsupported_definition`, `unresolved_dependency`, `missing_context`. An SDK SHALL NOT report a reason this spec does not define. A new cause lands in this spec before an SDK reports it.

Unresolved flags SHALL stay absent from the snapshot's flags. Exposing them SHALL NOT change the snapshot's key list, the values returned by the enablement, value and payload accessors, or the flags attached by capture enrichment.

Reading the unresolved flags SHALL use only the snapshot and SHALL NOT issue a flag-evaluation request, mark any flag as accessed for `onlyAccessed()`, or emit `$feature_flag_called`.

Filtered snapshots returned by `only(...)` / `onlyAccessed()` scope capture enrichment and SHALL NOT carry unresolved entries. The in-memory filters SHALL treat an unresolved key as any other key absent from the source snapshot. The original snapshot is the surface for inspecting unresolved flags.

#### Scenario: Local-only evaluation reports an experience continuity flag as unresolved (@unresolved_flags_capable)
- **GIVEN** local feature flag definitions resolve "beta-ui" for distinct id "user-123" as true
- **AND** the local feature flag definition for "checkout" has experience continuity enabled
- **WHEN** evaluate flags is called for distinct id "user-123" with local-only evaluation enabled
- **THEN** the snapshot should contain "beta-ui" with value true
- **AND** the snapshot should not contain "checkout"
- **AND** the snapshot unresolved flags should contain "checkout" with reason "experience_continuity"
- **AND** no remote feature flag evaluation request should have been sent
- **AND** no event named "$feature_flag_called" should be enqueued
- **AND** snapshot only accessed should return no flags
- **WHEN** snapshot only is called with flag keys "beta-ui" and "checkout"
- **THEN** the filtered snapshot unresolved flags should be empty

#### Scenario Outline: Each inconclusive cause reports its unresolved reason (@unresolved_flags_capable)
- **GIVEN** <definition>
- **AND** the local feature flag definition for "checkout" has experience continuity disabled
- **WHEN** evaluate flags is called for distinct id "user-123" <call> and with local-only evaluation enabled
- **THEN** the snapshot should not contain "checkout"
- **AND** the snapshot unresolved flags should contain "checkout" with reason "<reason>"

  | definition | call | reason |
  | local feature flag definitions include a flag "checkout" matching person property "plan" with operator "exact" and value "pro" | without person property "plan" | missing_context |
  | local feature flag definitions include a device-bucketed flag "checkout" with only person-aggregated conditions with a partial rollout | without a device id | missing_context |
  | local feature flag definitions include a flag "checkout" matching person property "plan" with an operator this SDK version does not recognize | with person property "plan" equal to "enterprise" | unsupported_definition |
  | local feature flag definitions include a flag "checkout" matching a static cohort | without person properties | unsupported_definition |
  | local feature flag definitions include a flag "checkout" matching a static cohort and person property "plan" with operator "exact" and value "pro" | without person property "plan" | unsupported_definition |
  | local feature flag definitions include a flag "checkout" matching person property "plan" with operator "exact" and value "pro" and a static cohort | without person property "plan" | unsupported_definition |

#### Scenario: A flag blocked by an unresolved dependency reports the dependency (@unresolved_flags_capable)
- **GIVEN** the local feature flag definition for "checkout" has experience continuity enabled
- **AND** local feature flag definitions include a flag "beta-ui" that depends on "checkout" equaling true
- **WHEN** evaluate flags is called for distinct id "user-123" with flag key "beta-ui" and local-only evaluation enabled
- **THEN** the snapshot should not contain "beta-ui"
- **AND** the snapshot unresolved flags should contain "beta-ui" with reason "unresolved_dependency"
- **AND** the snapshot unresolved flags should not contain "checkout"

#### Scenario: A flag that depends on a flag with no loaded definition reports an unsupported definition (@unresolved_flags_capable)
- **GIVEN** no local feature flag definition is loaded for "checkout"
- **AND** local feature flag definitions include a flag "beta-ui" that depends on "checkout" equaling true
- **WHEN** evaluate flags is called for distinct id "user-123" with flag key "beta-ui" and local-only evaluation enabled
- **THEN** the snapshot should not contain "beta-ui"
- **AND** the snapshot unresolved flags should contain "beta-ui" with reason "unsupported_definition"
- **AND** the snapshot unresolved flags should not contain "checkout"

#### Scenario: A flag resolved by remote fallback is not unresolved (@unresolved_flags_capable)
- **GIVEN** the local feature flag definition for "checkout" has experience continuity enabled
- **AND** remote feature flag evaluation for distinct id "user-123" returns:
  | key      | value |
  | checkout | true  |
- **WHEN** evaluate flags is called for distinct id "user-123"
- **THEN** the snapshot should contain "checkout" with value true
- **AND** the snapshot unresolved flags should be empty

#### Scenario Outline: A remote fallback that does not resolve the flag leaves it unresolved (@unresolved_flags_capable)
- **GIVEN** the local feature flag definition for "checkout" has experience continuity enabled
- **AND** <fallback outcome>
- **WHEN** evaluate flags is called for distinct id "user-123"
- **THEN** the snapshot should not contain "checkout"
- **AND** the snapshot unresolved flags should contain "checkout" with reason "experience_continuity"
- **WHEN** snapshot enablement is read for "checkout"
- **THEN** the "$feature_flag_called" event for flag "checkout" should report error "local_evaluation_inconclusive"
- **AND** the "$feature_flag_called" event for flag "checkout" should not report error "flag_missing"

  | fallback outcome |
  | the next remote feature flag evaluation request fails |
  | remote feature flag evaluation for distinct id "user-123" returns no flags |

#### Scenario: A key without a local definition is missing, not unresolved (@unresolved_flags_capable)
- **GIVEN** local feature flag definitions resolve "beta-ui" for distinct id "user-123" as true
- **AND** no local feature flag definition is loaded for "typo-flag"
- **AND** remote feature flag evaluation for distinct id "user-123" returns no flags
- **WHEN** evaluate flags is called for distinct id "user-123" with flag keys:
  | key       |
  | beta-ui   |
  | typo-flag |
- **AND** snapshot enablement is read for "typo-flag"
- **THEN** the snapshot unresolved flags should be empty
- **AND** the "$feature_flag_called" event for flag "typo-flag" should report error "flag_missing"

#### Scenario: A flag outside the requested keys is not unresolved (@unresolved_flags_capable)
- **GIVEN** local feature flag definitions resolve "beta-ui" for distinct id "user-123" as true
- **AND** the local feature flag definition for "checkout" has experience continuity enabled
- **WHEN** evaluate flags is called for distinct id "user-123" with flag keys:
  | key     |
  | beta-ui |
- **THEN** the snapshot should contain "beta-ui" with value true
- **AND** the snapshot unresolved flags should be empty
- **AND** no remote feature flag evaluation request should have been sent

#### Scenario: An inactive flag is resolved as false, not unresolved (@unresolved_flags_capable)
- **GIVEN** the local feature flag definition for "checkout" has experience continuity enabled
- **AND** the local feature flag definition for "checkout" is inactive
- **WHEN** evaluate flags is called for distinct id "user-123" with local-only evaluation enabled
- **THEN** the snapshot should contain "checkout" with value false
- **AND** the snapshot unresolved flags should be empty

#### Scenario: An inactive flag of an unknown config version is unresolved (@unresolved_flags_capable)
- **GIVEN** the local feature flag definition for "checkout" is inactive and has `filters.version` 3
- **WHEN** evaluate flags is called for distinct id "user-123" with local-only evaluation enabled
- **THEN** the snapshot should not contain "checkout"
- **AND** the snapshot unresolved flags should contain "checkout" with reason "unsupported_definition"

### Requirement: Warning for flags local evaluation never resolves

An SDK that evaluates flags locally SHOULD log a diagnostic warning, when the platform exposes SDK logging, for each loaded definition that local evaluation can never resolve: a flag whose unresolved reason would be `experience_continuity` or `unsupported_definition`. These causes come from the definition, so the SDK knows them when definitions load. A flag that can be unresolved only for `missing_context` or `unresolved_dependency` does not trigger the warning, because those causes depend on the call or on another flag. This applies whether or not the SDK exposes unresolved flags. An SDK that logs the warning SHALL follow the rules below.

For server SDKs, the definition-load warning SHALL exclude flags whose `evaluation_runtime` is `"client"`. This exclusion applies to both `experience_continuity` and `unsupported_definition`, for API and shared-cache loads. Flags with runtime `"server"` or `"all"`, a null runtime, or no runtime field remain eligible for the warning. SDKs SHALL retain the runtime metadata needed to make this distinction when decoding or hydrating definitions. Treating a null or absent runtime as eligible for this warning does not change "Snapshot evaluation runtime access", where a flag with an unknown runtime matches no runtime criterion.

The SDK SHALL retain client-only definitions and their normal local evaluation behavior. Suppressing this warning SHALL NOT remove definitions, change evaluation results, or prevent a caller from evaluating a client-only flag locally for browser bootstrapping.

The warning SHALL name the flag and the reason. The SDK SHALL NOT repeat the warning for the same flag until that flag's definition changes. A refresh that leaves the definition unchanged, including a not-modified response or a shared-cache load, SHALL NOT repeat it.

A server SDK SHALL stop tracking a flag as warned when its definition becomes client-only. If that flag's `evaluation_runtime` later changes to anything other than `"client"` (including null or removal of the field) and it remains unresolvable from its definition, the SDK SHALL warn again.

The warning helps a developer notice the flag early. It does not replace the per-snapshot reporting in "Snapshot unresolved flag reporting", which also covers `missing_context`.

#### Scenario Outline: Loading a definition that local evaluation never resolves logs one warning (@unresolvable_flag_warning_capable)
- **GIVEN** SDK logging is enabled
- **AND** the local feature flag definition for "checkout" has experience continuity enabled
- **WHEN** local feature flag definitions are refreshed successfully using "<refresh result>"
- **THEN** exactly one warning naming "checkout" and reason "experience_continuity" should be logged
- **AND** no remote feature flag evaluation request should have been sent

  | refresh result |
  | unchanged definitions |
  | 304 not modified |
  | successful shared-cache load |

#### Scenario: A changed definition that local evaluation never resolves logs the warning again (@unresolvable_flag_warning_capable)
- **GIVEN** SDK logging is enabled
- **AND** the local feature flag definition for "checkout" has experience continuity enabled
- **WHEN** local feature flag definitions are refreshed successfully with a changed definition for "checkout" that still has experience continuity enabled
- **THEN** exactly two warnings naming "checkout" and reason "experience_continuity" should be logged

#### Scenario Outline: Server definition loads do not warn about client-only flags (@unresolvable_flag_warning_capable)
- **GIVEN** SDK logging is enabled
- **AND** <definition>
- **AND** the local feature flag definition for "checkout" reports evaluation runtime "client"
- **WHEN** local feature flag definitions are refreshed successfully using "<refresh result>"
- **THEN** no warning naming "checkout" should be logged
- **AND** no remote feature flag evaluation request should have been sent

  | definition | refresh result |
  | the local feature flag definition for "checkout" has experience continuity enabled | changed definitions |
  | the local feature flag definition for "checkout" has experience continuity enabled | successful shared-cache load |
  | local feature flag definitions include a flag "checkout" matching a static cohort | changed definitions |
  | local feature flag definitions include a flag "checkout" matching a static cohort | successful shared-cache load |

#### Scenario Outline: Definitions not restricted to client runtime still log warnings (@unresolvable_flag_warning_capable)
- **GIVEN** SDK logging is enabled
- **AND** <definition>
- **AND** the local feature flag definition for "checkout" <runtime step>
- **WHEN** local feature flag definitions are refreshed successfully using "changed definitions"
- **THEN** exactly one warning naming "checkout" and reason "<reason>" should be logged
- **AND** no remote feature flag evaluation request should have been sent

  | definition | runtime step | reason |
  | the local feature flag definition for "checkout" has experience continuity enabled | reports evaluation runtime "server" | experience_continuity |
  | the local feature flag definition for "checkout" has experience continuity enabled | reports evaluation runtime "all" | experience_continuity |
  | the local feature flag definition for "checkout" has experience continuity enabled | reports evaluation runtime null | experience_continuity |
  | the local feature flag definition for "checkout" has experience continuity enabled | reports no evaluation runtime | experience_continuity |
  | local feature flag definitions include a flag "checkout" matching a static cohort | reports evaluation runtime "server" | unsupported_definition |

#### Scenario Outline: Suppressing client-only warnings preserves local evaluation (@unresolvable_flag_warning_capable)
- **GIVEN** SDK logging is enabled
- **AND** local feature flag definitions resolve "client-flag" for distinct id "user-123" as true
- **AND** the local feature flag definition for "client-flag" reports evaluation runtime "client"
- **AND** the local feature flag definition for "checkout" has experience continuity enabled
- **AND** the local feature flag definition for "checkout" reports evaluation runtime "client"
- **WHEN** local feature flag definitions are refreshed successfully using "<refresh result>"
- **AND** evaluate flags is called for distinct id "user-123" with local-only evaluation enabled
- **THEN** the snapshot should contain "client-flag" with value true
- **AND** the snapshot unresolved flags should contain "checkout" with reason "experience_continuity"
- **AND** no warning naming "checkout" should be logged
- **AND** no remote feature flag evaluation request should have been sent

  | refresh result |
  | changed definitions |
  | successful shared-cache load |

#### Scenario: A flag returning from client-only to server runtime warns again (@unresolvable_flag_warning_capable)
- **GIVEN** SDK logging is enabled
- **AND** the local feature flag definition for "checkout" has experience continuity enabled
- **AND** the local feature flag definition for "checkout" reports evaluation runtime "server"
- **WHEN** local feature flag definitions are refreshed successfully using "changed definitions"
- **THEN** exactly one warning naming "checkout" and reason "experience_continuity" should be logged
- **WHEN** local feature flag definitions are refreshed successfully with a changed definition for "checkout" that reports evaluation runtime "client"
- **THEN** exactly one warning naming "checkout" and reason "experience_continuity" should be logged
- **WHEN** local feature flag definitions are refreshed successfully with a changed definition for "checkout" that reports evaluation runtime "server"
- **THEN** exactly two warnings naming "checkout" and reason "experience_continuity" should be logged
- **AND** no remote feature flag evaluation request should have been sent

### Requirement: Snapshot reads report experiment exposure

The snapshot SHALL retain, with each evaluated record, the evaluation details that `experiment-exposure` and the config version 2 attribution on `$feature_flag_called` need: the config version, the reason code, the rule ID, the rule type, the variant key, whether the record was read without a parse error and is not `failed`, whether local evaluation produced it, and, in an SDK that can put a bootstrapped or overridden value in a snapshot, that the value came from there. The flag ID, version, request ID, evaluation time and definitions-loaded time that the exposure copies from the paired `$feature_flag_called` event are already retained as the evaluation metadata of "Point-in-time flag values and enablement". Like the snapshot's values, these details SHALL NOT change after the snapshot is created.

A snapshot enablement or value read, or a typed read where the SDK has one, whose feature flag event decision is `true` SHALL apply the `experiment-exposure` rules to the details retained for that key, in the same step that reports `$feature_flag_called` under "Lazy feature-flag access tracking". The exposure therefore reports the assignment that the snapshot's evaluation produced, even when flag definitions or remote results changed after it. A read whose decision is `false` emits neither event, as "Snapshot feature flag event control" and `experiment-exposure` define.

Creating a snapshot, enumerating its keys, filtering it with `only(...)` or `onlyAccessed()`, reading a payload, and passing the snapshot to `capture(...)` SHALL NOT emit `$experiment_exposure`.

#### Scenario: Evaluation emits no experiment exposure until a flag is read
- **GIVEN** remote evaluation for distinct id "user-123" returns "checkout-flow" as a complete config version 2 experiment split with value true, rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **WHEN** `evaluateFlags("user-123")` is called and no accessor is called
- **THEN** no `$experiment_exposure` event is emitted
- **WHEN** `isEnabled("checkout-flow")` is then called on the snapshot
- **THEN** one `$feature_flag_called` and one `$experiment_exposure` event are emitted for "checkout-flow" with `$feature_flag_variant_key` "test"

#### Scenario: The exposure reports the snapshot's assignment
- **GIVEN** a snapshot for distinct id "user-123" retains "checkout-flow" as a split with rule id "3f6b1c2e-7a4d-4b8e-9c21-5d0e8f7a6b13" and variant key "test"
- **AND** a later definitions refresh would assign "user-123" variant key "control"
- **WHEN** `getFlag("checkout-flow")` is called on the original snapshot
- **THEN** the `$experiment_exposure` event has `$feature_flag_variant_key` "test"
- **AND** the read makes no feature-flag evaluation request

#### Scenario: Capture with a snapshot emits no exposure
- **GIVEN** a snapshot for distinct id "user-123" retains "checkout-flow" as a complete config version 2 experiment split with variant key "test"
- **AND** no accessor has been called on the snapshot
- **WHEN** an event is captured with the snapshot
- **THEN** the captured event has `$feature/checkout-flow` set from the snapshot
- **AND** no `$feature_flag_called` and no `$experiment_exposure` event is emitted
