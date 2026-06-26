# OpenFn Lightning — Why the Same Conclusion Applies

> This is an addendum to the n8n demo. Read that first.
> The core argument is identical. This document adds OpenFn-specific proof and covers
> the one feature a champion will cite.

---

## What OpenFn Lightning Is

OpenFn Lightning is an open-source data integration and workflow automation platform
built for governments and NGOs connecting health and humanitarian systems
(DHIS2, OpenMRS, CommCare, Salesforce, FHIR).
Its core design domain is **moving data between systems** on triggers and schedules.
It is not a business process management engine.

---

## The Same Structural Flaws — With OpenFn-Specific Proof

### No loops (documented, not inferred)

The n8n analysis showed loops require node duplication because n8n is a DAG.
OpenFn Lightning states this **explicitly in their own documentation**:

> *"Looping workflows are not supported so you have to connect paths to downstream steps."*
> — docs.openfn.org/documentation/build/workflows

Their v0.7.0 changelog records the architectural decision:

> *"Changed the underlying workflow building and execution infrastructure to align
> with a standard 'nodes and edges' design for directed acyclic graphs (DAGs)."*

REOPEN from REJECTED → PENDINGFORASSIGNMENT is a loop.
In OpenFn, this requires the same node duplication as n8n — or splitting into separate workflows.

---

### No persistent business entity state

OpenFn's "state" is a JavaScript object flowing through jobs **within a single run**.
When the run ends, that state is gone unless you write it somewhere yourself.

The only exception is **cron workflows**: the final state of the last successful cron run
is persisted to Postgres and becomes the *next* cron run's starting input.
This is designed for data sync cursors — tracking "last synced record ID."
It is **one object shared across the entire workflow**, not per-complaint state.

There is no mechanism to answer: *"What state is COMPLAINT-001 in right now?"*

---

### No wait/resume for human action

n8n has Wait nodes that can pause an execution and resume it when a human calls a webhook.
**OpenFn Lightning has no equivalent feature at all.**

The only workaround: split the workflow at the boundary. Workflow A runs, sends a notification,
and ends. When a human acts externally, a second webhook triggers Workflow B.
The audit trail is now split across two separate workflows with no native link between them.

---

### No RBAC at the process level

OpenFn's access control is project-scoped:

| Role | Can do |
|---|---|
| Viewer | View run history |
| Editor | Edit and run any workflow in the project |
| Admin | Manage credentials, retention settings |
| Owner | Delete project |

There is no mechanism to say:
- *"Only GRO role can trigger the ASSIGN step"*
- *"Only LME role can RESOLVE a complaint"*
- *"CITIZEN cannot call RESOLVE from PENDINGATLME"*

OpenFn controls **who can modify a workflow**. It does not control **who can perform which action
on which entity in which state**. Those are different problems.

---

### No SLA enforcement

Zero. No deadline timers, no escalation triggers, no breach detection built into the platform.
`MAX_RUN_DURATION_SECONDS` exists — it kills runaway jobs after a timeout.
That is an infrastructure safeguard, not a business SLA.

Any SLA enforcement requires a separate cron workflow querying an external database.
Same rebuttal as the n8n cron argument: you've built a second workflow to monitor the first,
with a polling blind spot on every breach interval.

---

### Audit trail: configurable retention, permanently deleted after

Run logs, work orders, and dataclips are retained for a configurable window.
After that: *"All history is removed from OpenFn and cannot be accessible on the platform."*

The configuration audit trail (who changed which workflow) is **accessible only to Superusers**
(platform admins), not project owners or admins. This was flagged in their 2024 year-end update
as a gap being addressed "in 2025" — current status unconfirmed.

Government audit trail requirement: 7 years, accessible to authorized reviewers.
OpenFn today: configurable window, permanently deleted, admin-only access.

---

## Where OpenFn Is Weaker Than n8n

n8n at least has:
- Wait nodes (pause/resume for human action — imperfect but exists)
- Code nodes with full JS (can implement complex logic inline)
- A general-purpose runtime designed for any automation

OpenFn is **more specialized**, not less, and specialized in the wrong direction:

- Built for **data pipelines between systems** (DHIS2 → OpenMRS, CommCare → Salesforce)
- Adaptors are for **reading/writing records**, not for managing process lifecycle
- No Wait/resume primitive of any kind
- No DIGIT adaptor exists. DIGIT would need the generic HTTP adaptor — same as calling any REST API

**OpenFn is further from a workflow engine than n8n, not closer.**

---

## The One Feature a Champion Will Cite: Collections

OpenFn Lightning (2024) added **Collections** — a high-performance key-value store
available across all runs in a project. Operations: `get()`, `set()`, `each()`, `remove()`.

A champion will say: *"Use Collections to store complaint state. Set `COMPLAINT-001 → PENDINGATLME`.
Now you have persistent, cross-run state."*

Here is why this does not solve the problem:

**No time-series history.** Collections stores the current value for a key.
It does not record when that value changed, what it was before, or who changed it.
DIGIT's workflow service stores the complete audit trail of every state transition.
Collections stores one row with a `createdAt` timestamp. The history is gone.

**No queryable state by value.** Collections supports pattern matching on *keys* and filtering
by *creation date*. It does not support: `get all keys where value.currentState = "PENDINGATLME"`.
To find all complaints in PENDINGATLME you must stream the entire collection and filter in memory —
O(n) on every query, no index, same problem as the n8n Executions API approach.

**Size limits.** 1MB on Free plan, 50MB on Growth+. 10,000 complaints with full context
at 1KB each = 10MB. You will hit the limit before you reach meaningful scale.

**No concurrent write protection.** Two complaints transitioning simultaneously both call
`set(COMPLAINT-X, newState)` — OpenFn provides no transaction or locking guarantee on Collections.
You have a race condition on state writes.

**The counter in one sentence:**
Collections is a cache and data-sharing tool. Using it as a state machine store means you have
reimplemented DIGIT's state persistence layer — without history, without indexes, without locks —
on top of a key-value cache with a size limit.

---

## The Definitive Comparison

| Capability | DIGIT Workflow Service | n8n (best attempt) | OpenFn Lightning |
|---|---|---|---|
| Loops in process graph | ✅ | ❌ duplicate nodes | ❌ explicitly unsupported |
| Persistent entity state | ✅ engine-owned | ❌ | ❌ (Collections workaround only) |
| Query by state | ✅ indexed API | ❌ | ❌ |
| Human wait/resume | ✅ | ⚠️ Wait node (imperfect) | ❌ none |
| Per-step RBAC | ✅ | ❌ | ❌ |
| SLA enforcement | ✅ | ❌ | ❌ |
| Audit trail | ✅ indefinite | ❌ 14-day default | ❌ configurable, deleted after |
| In-flight case migration | ✅ YAML change, zero code | ❌ rewire + SQL migration | ❌ rewire + Collections migration |
| DIGIT adaptor | ✅ native | ⚠️ community node exists | ❌ none |

---

## The Closing Line for OpenFn

> "n8n is a general automation tool being asked to do something it wasn't designed for.
> OpenFn is a data integration tool being asked to do something it wasn't designed for.
> Neither of them is a workflow engine.
>
> The question is not whether these tools are good at what they do —
> they are. The question is whether they can replace a stateful process engine.
> The answer is the same for both: no.
> And with OpenFn, the gap is actually larger, because it doesn't even have Wait nodes."

---

## If the Challenger Says "OpenFn + Collections + Postgres"

Same rebuttal as the n8n + Postgres counter:

> "You've now wired OpenFn jobs to write state to Postgres after every step,
> built a query endpoint to find complaints by state,
> written SLA crons, written role validation logic in JavaScript,
> and written a data migration plan for in-flight cases when the process definition changes.
>
> You have reimplemented DIGIT's workflow service in OpenFn jobs and SQL.
> That is the definition of the wrong abstraction."
