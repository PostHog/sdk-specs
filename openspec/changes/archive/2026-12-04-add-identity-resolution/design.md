## Context

The SDK specs describe SDK behavior, and the SDK test harness checks them against a mock server.
This spec describes backend behavior.
`openspec/project.md` allows that: every requirement must trace to real behavior in a shipped SDK "or the relevant backend service".

Every requirement here was read from `PostHog/posthog` at commit `a72164e1387` (master on 2026-12-04).
The code was read first.
The examples file was then replayed through the ingestion pipeline and the identity service at that commit, and every case passed.
That run corrected one case: a merge over the limit still restricts the target.

Ingestion has one merge path.
The Node.js ingestion pipeline decides which events are links and checks the distinct IDs.
It then calls the identity service, which decides the outcome.
The spec describes neither one's internals, only what goes in and what comes out.

### Evidence

Paths are relative to the `PostHog/posthog` repo root.
`node/` stands for `nodejs/src/ingestion/common/`, and `identity/` for `rust/personhog-identity/src/`.

| Requirement | Behavior | Where |
| --- | --- | --- |
| Person creation | An event with person processing on creates the person, with the event's `$set`, `$set_once` and timestamp. | `node/persons/person-property-service.ts:28-51` |
| Person creation | `is_identified` at creation is the link flag, which only a link sets. | `node/persons/person-property-service.ts:50`, `node/persons/person-merge-service.ts:306` |
| Person creation | An event with person processing off gets a placeholder person that is never stored. | `node/steps/event-processing/process-personless-step.ts:73-106`, `node/steps/event-processing/process-persons-step.ts:47-49` |
| Linking events | The three event names and their source properties. `$identify` tests that the key is present. The alias events test that the value is not empty. | `node/persons/person-merge-service.ts:136-163` |
| Linking events | The source is the first argument of `merge`, the target is the event's `distinct_id`. | `node/persons/person-merge-service.ts:140-145`, `:157-162`, `:278-283` |
| Link outcomes | Same string: returns before anything else, so `is_identified` does not change. | `node/persons/person-merge-service.ts:285-288` |
| Link outcomes | Target with no person: adopt the first eligible source's person, or create the target's person. A restricted source is not eligible. | `identity/service/merge.rs:668-774` |
| Link outcomes | Source with no person: attach it to the target's person. | `identity/service/merge.rs:393-394`, `:417-440` |
| Link outcomes | Same person: no-op. This check comes before the restriction check, so direction does not matter. | `identity/service/merge.rs:395-397` |
| Link outcomes | Restricted source: skipped. | `identity/service/merge.rs:402-405`, `identity/lifecycle/merge.rs:877-889`, `:1304-1311` |
| Link outcomes | Two persons, source not restricted: the merge saga moves the source's distinct IDs and removes its person. | `identity/service/merge.rs:406-409`, `identity/lifecycle/merge.rs:1-32` |
| Merge properties | Target wins each key it has, sources fill absent keys, then `$set` overrides and `$set_once` fills. | `rust/personhog-leader/src/service.rs:1791-1840` |
| Merge properties | `created_at` is the minimum. A merged person is always identified. | `rust/personhog-leader/src/service.rs:1946-1961` |
| Merge restriction | The link flag is set for every link with two different, linkable IDs, before the source is looked at. | `node/persons/person-merge-service.ts:306` |
| Merge restriction | The identity service sets the flag for attached, same-person and refused links alike, and does not for blocked IDs. | `identity/service/merge.rs:493-500`, `:571-612` |
| Merge restriction | A refused link returns the target's person, and the event's properties and the flag are applied to it. | `node/persons/person-merge-service.ts:673-694`, `node/persons/person-event-processor.ts:22-44` |
| Merge restriction | `$merge_dangerously` allows a restricted source. | `node/persons/person-merge-service.ts:499`, `identity/service/merge.rs:402` |
| Blocked IDs | The lists, the quoted variants, NUL and the 400 code point limit. | `nodejs/src/common/persons/person-utils.ts:33-95` |
| Blocked IDs | The identity service has the same lists. | `identity/lifecycle/validation.rs:20-94` |
| Blocked IDs | A blocked link returns before the link flag is set. The event then goes through normal person processing. | `node/persons/person-merge-service.ts:289-304`, `node/persons/person-event-processor.ts:41-43` |
| Person processing off | The four events that are dropped, and both warnings. | `node/steps/event-processing/normalize-process-person-flag-step.ts:9`, `:42-71` |
| Merge limit | The source's person is skipped, not merged in parts. | `identity/lifecycle/merge.rs:904-940` |
| Merge limit | The target is still marked, because the aborted merge delivers the event's writes to it. | `identity/service/merge.rs:571-612` |
| Merge limit | The event goes to the dead-letter queue with the warning. The default limit is 10,000. | `node/persons/person-event-processor.ts:24-27`, `:52-76`, `nodejs/src/ingestion/config.ts:341` |
| Warning names | The registry of ingestion warning types. | `node/ingestion-warning-types.ts:47-56`, `:96-100` |

## Goals / Non-Goals

**Goals:**

- One place that states what the identity events do, which the SDK specs and the public docs can point at.
- Scenarios that a test can run against real ingestion.
- The current behavior, including the parts that surprise people.

**Non-Goals:**

- Changing any behavior. A gap becomes a follow-up, not a requirement.
- Picking winners in the `identify` and `alias` specs.
- Journey scenarios across several SDK surfaces.
- How ingestion does it: storage, services, retries and the order of internal steps.
- Outcomes that depend on timing: two links that race, a service that is unavailable, and the warnings `merge_race_condition` and `merge_settled_failure`.
- Group identity (`$groupidentify`) and person deletion.
- Public docs.

## Decisions

### 1. The spec lives in sdk-specs, not in `PostHog/posthog`

The readers are SDK authors, and the specs that depend on it are here.
A spec in the backend repo would not be read when an SDK spec changes.
The cost is that the spec and the code live in two repos, which decision 3 covers.

### 2. Applicability is "backend", a new value

The other specs use `client`, `server` or `both`.
None fits: every SDK relies on this contract and no SDK implements it.
The Applicability section says so plainly, and the README scope column says "ingestion contract".

### 3. The scenarios are also a data file

`acceptance/private/identity-resolution.examples.json` holds every scenario as a case: wire events in, persons out.
There is precedent for a JSON examples file next to a feature: `acceptance/private/exception-event-metadata.examples.json`.

A case has:

- `id`, `requirement` and `scenario`. The last two are the exact titles in `spec.md`.
- `given` and `when`: ordered lists of wire events.
- `then.persons`: every person that owns a distinct ID named in the case.
- `then.warnings`: the ingestion warning types that the `when` events emit.
- `then.when_events`: `dropped` or `dead_lettered`, when the `when` events are not stored.
- `config`, when the case needs a deployment setting.
- `mirrors`, when the case replays the event stream of an SDK acceptance scenario. Eight cases do, so the outcome of what the SDK specs prescribe is tested and not only described.
- `intended`, on a mirrored case whose outcome is not what the SDK scenario most likely means. Three cases have it: both server `alias` states and the personless server `identify`. A runner can assert it to show the gap as a failing check.

The starting state is given as earlier events, not as database rows.
That keeps the file independent of how ingestion stores persons, and it means any implementation can replay a case.

A scenario that says "a link" has one case for `$identify` and one for `$create_alias`.
The blocked distinct IDs are a table, `blocked_source_cases`, that expands to one case per value.

No Gherkin feature file is added.
The harness steps drive an SDK, and there is no SDK here to drive.

Alternatives considered:

- Gherkin with new backend steps. Rejected: the harness would need a real ingestion backend, which it does not have.
- Tests in `PostHog/posthog` only, with no file here. Rejected: the spec and the tests would then be two hand-written copies.

### 4. How the examples file is run

A contract test in `PostHog/posthog` loads the file, sends each case's events through person processing, and compares the result.
It is a follow-up in that repo, not part of this change.

Later, the same file can check SDKs.
The harness already captures the events an SDK sends.
A journey scenario can feed those events to a small reference model of this contract and assert on the persons.
That is the "journey scenarios" follow-up.

### 5. Requirement and scenario titles are the link between the two files

The data file refers to scenarios by title.
A check at review time confirms that every scenario has at least one case and every case names a real scenario.
It was run for this change: 28 scenarios, 42 cases plus the blocked ID table.

## Risks / Trade-offs

- [The spec drifts from ingestion] → The contract test in `PostHog/posthog`. Until it exists, the evidence table is the only check, and it is pinned to one commit.
- [The examples file drifts from `spec.md`] → Titles are matched by a script at review time. A CI check in this repo would be better and is not part of this change.
- [Readers take current behavior for intended behavior] → The spec's "Known sharp edges" section names the cases that surprise people, and the proposal lists the follow-ups.
- [The blocked ID list changes in the backend] → The list is copied here. The contract test's table cases fail when a listed value stops being blocked. A newly blocked value is not detected.

## Open Questions

- How the `PostHog/posthog` test gets the examples file: a pinned sdk-specs revision fetched in CI, a vendored copy with a drift check, or a git submodule.
- Ordering. A link's outcome depends on the state when the event is processed. Capture keys events by project and `distinct_id`, so events for one distinct ID are processed in order. The events for a link's target and source are two different keys, and they are not ordered against each other. Events that capture reroutes for load are not ordered at all. No requirement covers this yet, because the guarantee was not traced end to end.
- An `$identify` event whose `$anon_distinct_id` is JSON `null` reads as the string `null`, which is blocked. Not written as a scenario, because it was not confirmed that the property reaches person processing unchanged.
- Whether capture rejects any blocked distinct ID before ingestion sees it. The spec states what ingestion does with the event when it arrives.
