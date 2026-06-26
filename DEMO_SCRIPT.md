# Live Demo: Why n8n Cannot Replace DIGIT Workflow Service

> **Scope**: This demo covers n8n specifically. OpenFn analysis is a separate document.

---

## Setup (do before the meeting)

```bash
# Start n8n
n8n start

# Open browser
open http://localhost:5678
```

Import all three workflows (drag-and-drop JSON into n8n UI, or Menu → Import):
1. `~/Downloads/digit-pgr-egov-workflows/M9EUeRiZKM_Wz5aRh1Rxv-state_logic.json`   ← "state-logic"
2. `~/Downloads/digit-pgr-egov-workflows/5KEBYPUDEtjy6hpJgJ0PG-graph_based.json`     ← "graph-based"
3. `~/Downloads/digit-pgr-egov-workflows/wait-node-approach.json`                    ← "wait-node"

---

## The Opening Line

> "We didn't just argue about whether n8n can replace the workflow service.
> We actually built it. Three separate attempts. Each one shows a different reason it fails.
> Let's go through them."

---

## ACT 1 — The Config Approach (state_logic.json)

**Open `state_logic` in n8n editor.**

**Lead with the structure, not the bug.**

> "The idea here was: use n8n Set nodes to store state config, and Switch nodes to route actions.
> Pure data — no code. Look at the layout.
> 9 rows, each row is a state: STATE_CONFIG → STATE_ACTIONS → ACTION_CONFIG.
> 27 nodes for an 8-state workflow. Already 3× more complex than the YAML."

**Zoom out to show all 9 rows are disconnected from each other.**

> "Now look at this. None of these rows are connected.
> And here's why: there's no mechanism in n8n to say
> 'when complaint-123 transitions from state A to state B, move execution to that state's row.'
> n8n executes a fixed graph from top to bottom. It doesn't jump between rows based on data.
> These rows cannot be connected into a working state machine.
> They're static config tables — not a process engine."

**Click into STATE_CONFIG → show the stickies on the right.**

> "The stickies on the right are the six things this approach cannot do, structurally:
> No state store — nothing persists between executions.
> No loops — n8n is a DAG, it cannot route backwards.
> No RBAC enforcement — the role check lives nowhere.
> No SLA enforcement — the SLA value is a number in a field, nothing acts on it.
> No queryable state — you cannot filter executions by business entity state.
> No audit retention — pruned after 14 days by default.
>
> These are not implementation gaps. They are architectural gaps.
> You cannot add a node to fix any of them."

**Transition: "So we tried code instead of config."**

---

## ACT 2 — The Code Approach (graph_based.json)

**Open `graph-based` in n8n editor.**

> "This time: real JavaScript Code nodes for every state and action.
> No config shortcuts. Let me show you what correct logic looks like."

**Click `STATE: INIT` → show the code.**

> "This initializes the workflow context: businessId, tenantId, currentState = INIT,
> SLA timer starts, audit trail opens. This is real."

**Click `ACTION: APPLY` → show the code.**

> "This validates RBAC — it checks the user's role against an allowedRoles list.
> It enforces the current state must be INIT before APPLY is allowed.
> It writes a timestamped audit entry. Every action node does this."

**Now zoom out.**

> "PGR has 8 unique states. How many Code nodes do we have?"

**Select all → show: 28 total nodes, 21 Code nodes, 1,019 lines of JavaScript.**

> "1,019 lines. Not 50. Why?"

**Highlight PENDINGFORASSIGNMENT1, PENDINGFORASSIGNMENT2, PENDINGFORASSIGNMENT3.**

> "PENDINGFORASSIGNMENT appears three times. PENDINGATLME appears twice.
> PGR has loops: a rejected complaint reopens back to PENDINGFORASSIGNMENT.
> A reassigned complaint loops back to PENDINGATLME.
> n8n cannot express a loop. So for every path that revisits a state, you duplicate every node on that path.
> 8 states in DIGIT. 11 state nodes in n8n — and growing with every loop in the process."

**Now trigger the webhook:**

```bash
curl -s -X POST http://localhost:5678/webhook/workflow/execute \
  -H "Content-Type: application/json" \
  -d '{"businessId":"COMPLAINT-001","tenantId":"pb.amritsar","citizenId":"cit-1","channel":"WEB","runtime":{"user":"cit-1","role":"CITIZEN"}}' \
  | python3 -m json.tool
```

> "Complaint created. Execution completed — status: Success.
> Now the critical question:"

**Open Executions panel. Show the filter options.**

> "Where is COMPLAINT-001 right now? What state is it in?
> Let's filter the Executions panel."

Show the filter options: Status (success/error/waiting), Date range, Workflow name.

> "Status. Date. Workflow name. That's it.
> There is no filter for business entity state. No filter for which complaint.
> No filter for PENDINGFORASSIGNMENT.
>
> This is the fundamental gap: n8n tracks *whether an automation ran*.
> A workflow service tracks *what state a business entity is in*.
> These are different problems. n8n solves the first one."

**Show the DIGIT equivalent:**

```bash
# DIGIT answers this instantly:
curl "http://digit-server/egov-workflow-v2/egov-wf/process/_search?\
businessService=PGR&state=PENDINGFORASSIGNMENT&tenantId=pb.amritsar"
# Returns: every complaint in that state, with audit history, SLA breach status, assignees
```

---

## ACT 3 — The Wait Node Approach (wait-node-approach.json)

> "The strongest counter-argument is the Wait node approach.
> 'Keep one execution open per complaint. Pause at each state. Resume when a human acts.'
> We built that too."

**Open `wait-node-approach.json`.**

> "One execution per complaint. 5 Wait nodes — one at each human decision point.
> GRO resumes to ASSIGN or REJECT. LME resumes to RESOLVE or REASSIGN.
> This is the most convincing-looking attempt."

**Scroll to the red dead-end stickies.**

> "REOPEN from RESOLVED should go back to PENDINGFORASSIGNMENT. That is a loop.
> This execution has already passed that node. There is no node to connect to.
>
> The only fix: start a brand new execution for the same complaint.
> Now the complaint's audit trail is split across two executions.
> The first execution shows 'Succeeded' even though the complaint is still open.
> The second execution has no context from the first.
> You have broken the 'one execution per complaint' model — the core premise of this approach —
> to handle one loop."

**Now trigger two complaints and pause them both:**

```bash
curl -s -X POST http://localhost:5678/webhook/pgr/complaints/_create \
  -H "Content-Type: application/json" \
  -d '{"businessId":"COMPLAINT-001","tenantId":"pb.amritsar","citizenId":"cit-1","runtime":{"user":"cit-1","role":"CITIZEN"}}' | python3 -m json.tool

curl -s -X POST http://localhost:5678/webhook/pgr/complaints/_create \
  -H "Content-Type: application/json" \
  -d '{"businessId":"COMPLAINT-002","tenantId":"pb.amritsar","citizenId":"cit-2","runtime":{"user":"cit-2","role":"CITIZEN"}}' | python3 -m json.tool
```

**Open Executions panel. Both show "Waiting".**

> "Two complaints, both 'Waiting.' Same problem as before:
> which one is at Wait #1 (PENDINGFORASSIGNMENT) and which is at Wait #2 (PENDINGATLME)?
> You cannot filter by that. 1,000 complaints = 1,000 executions all showing 'Waiting'
> with no business-level distinction.
>
> And each of those 1,000 waiting executions is stored as a full JSON payload in n8n's
> `execution_data` table — the entire execution context, serialized, one row per complaint.
> That table has no index on business entity. No archival tier. No compression.
> At 10,000 complaints, every query n8n makes against that table gets slower.
> n8n's execution store is designed to hold short-lived automation runs, not
> thousands of open business process records for months at a time."

---

## ACT 4 — The 14-Day Trap

**Go to n8n Settings → show Pruning / environment variable.**

> "One thing applies to all three approaches. n8n deletes execution data by default after 14 days.
> `EXECUTIONS_DATA_MAX_AGE = 336` hours."

Show the setting.

> "A complaint opened today and closed in 20 days — its audit trail is deleted before it closes.
> A complaint opened today that's still open in a year — its execution is pruned mid-lifecycle.
> Government audit trail requirement: 7 years.
> n8n default: 14 days."

---

## ACT 5 — What We Actually Shipped

**Show the screenshots or open the DIGIT node workflow.**

> "So what did we ship? We wrapped the DIGIT workflow service as a custom n8n node."

**Show the DIGIT node configuration: Resource: Workflow, Operation: Transition → Execute.**

> "This node takes a tenantId, access token, and request body.
> It makes one HTTP POST to `/egov-workflow-v2/egov-wf/process/_transition`.
> That's the entire node. 40 lines of HTTP wrapper."

**Show the response: `currentState` is a UUID.**

> "The response contains `currentState: '82543da3-01fe-40b8-9458...'`
> n8n has no idea what that means. DIGIT's database does.
> The state machine lives in DIGIT. n8n is routing an HTTP call.
>
> If n8n could replace our workflow service,
> we wouldn't have needed to build a node that calls it."

---

## The Closing Statement

> "Three attempts. Same result each time:
>
> **Attempt 1** — Config nodes: 27 nodes, structurally incapable of routing by business entity state. Abandoned.
>
> **Attempt 2** — Code nodes: 1,019 lines of JavaScript, 11 state nodes instead of 8 because loops require duplication — still no persistence, no queryable state, no SLA enforcement, audit deleted in 14 days.
>
> **Attempt 3** — Wait nodes: one execution per complaint, loops still hit dead ends, 1,000 complaints = 1,000 undifferentiated 'Waiting' executions, pruned after 14 days.
>
> The question was never 'can n8n automate things?' It can.
> The question was 'can n8n manage the lifecycle state of a business entity at scale?'
> It cannot. That is what a workflow service does.
> They are different tools solving different problems."

---

## When They Push Back

### "Just add a Postgres node to store state"

> "Let's follow that to its conclusion.
> You add a Postgres node after every Code node to write the current state.
> You add a Postgres node at the start to read the current state.
> You write queries to enforce valid transitions.
> You write queries to check roles.
> You write a query endpoint for `GET /complaints?state=PENDINGATLME`.
>
> Now answer this: the PGR workflow definition changes — QA_REVIEW is added between PENDINGATLME and RESOLVED.
>
> In DIGIT: update the YAML, deploy. In-flight complaints sitting at PENDINGATLME automatically see the new transition. Zero code changes.
>
> In your n8n + Postgres build: you rewrite the Code nodes, rewire the DAG, update the SQL schema, write a data migration for every complaint currently paused at PENDINGATLME in your Postgres table, redeploy, and manually verify nothing broke mid-lifecycle.
>
> DIGIT's workflow service is not proprietary. It is open-source YAML config any developer can read and change in five minutes. Your Postgres + n8n build is custom code that only the person who wrote it fully understands — and it has no migration model for in-flight cases.
>
> You have not replaced the workflow service. You have reimplemented it manually, worse, with no upgrade path."

### "The n8n API can query executions"

> "Yes — `GET /api/v1/executions` exists. It returns execution metadata: status, start time, workflow name.
> To find which complaints are in PENDINGATLME, you would need to:
> 1. Fetch every active execution
> 2. Download each execution's full data payload
> 3. Parse the `currentState` field from each one
> 4. Filter client-side
>
> That's O(n) on every business query with no index. At 10,000 complaints, this is unusable.
> DIGIT's `process/_search` is a single indexed DB query."

### "Set pruning to 7 years"

> "You can. Set `EXECUTIONS_DATA_MAX_AGE` to 61,320 hours.
> Now you're storing 7 years of execution payloads — full JSON bodies for every execution —
> in n8n's SQLite or Postgres execution table, which has no archival model, no compression,
> and no separate cold-storage tier.
> DIGIT's workflow service has a proper audit archival design for exactly this requirement.
> n8n's execution store is not designed for 7-year retention at scale."

### "Use `$getWorkflowStaticData()` to store state"

> "n8n has a built-in key-value store per workflow — `$getWorkflowStaticData('global')`.
> Let's follow that to its conclusion.
>
> It's one flat object, shared across all executions of that workflow.
> To store state for 1,000 complaints you'd build a manual map inside it:
> `{ 'COMPLAINT-001': 'PENDINGATLME', 'COMPLAINT-002': 'RESOLVED', ... }`
>
> Three problems immediately:
> First — concurrent writes. Two complaints transitioning at the same second both read,
> modify, and write the same object. One overwrites the other. You have a race condition
> with no locking mechanism.
> Second — there is no query API. You cannot call 'give me all keys where value = PENDINGATLME.'
> You read the entire object and filter in memory.
> Third — it's per-workflow. If you ever duplicate or version the workflow,
> the state map does not follow.
>
> You are building a global mutable singleton to manage business process state.
> That is not a workflow service. That is a bug."

### "Add an n8n cron to enforce SLA"

> "Yes, you can add a cron workflow that queries Postgres every 15 minutes for overdue complaints
> and fires an escalation. That technically works.
>
> But you have now written a second n8n workflow to monitor the first one.
> DIGIT fires SLA events automatically from the process definition — zero cron, zero polling,
> zero additional workflow to maintain.
>
> And your cron has a structural blind spot: complaints that breach SLA between two poll cycles
> are invisible until the next run. If SLA is 24 hours and your cron runs every 15 minutes,
> every breach is detected up to 15 minutes late. At 1,000 complaints, some will always fall
> through between cycles.
>
> DIGIT's SLA engine fires at the exact breach timestamp. No polling. No blind spot."

### "We can handle RBAC at the API gateway level"

> "You can enforce which users can call which webhook URL.
> You cannot enforce which role can perform which action on which state of which complaint
> without reading the complaint's current state from somewhere.
> That 'somewhere' is the workflow service. You've moved the problem, not solved it."

---

## Backup Challenge Questions

Ask the challenger to answer ONE of these live, in n8n:

**Q1 — Queryable state:**
> "Show me every complaint currently in PENDINGATLME, sorted by how long they've been there,
> with SLA breach status."

**Q2 — Invalid transition:**
> "I'm going to call RESOLVE on COMPLAINT-001 with a CITIZEN role.
> In DIGIT: automatic 400. Show me where n8n blocks this."

**Q3 — Add a state:**
> "Add a QA_REVIEW state between PENDINGATLME and RESOLVED.
> DIGIT: 6 lines of config.
> n8n: new Code nodes, rewired connections, updated Switch rules, new duplicate nodes for any loop that touches it.
> And: what happens to the 50 complaints currently paused at PENDINGATLME?"

**Q4 — Audit trail:**
> "Pull the complete history of COMPLAINT-001 from 45 days ago."
> In DIGIT: one API call. In n8n: pruned. Gone.
