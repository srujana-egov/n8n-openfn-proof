# The Side-by-Side That Ends the Debate

## The same PGR workflow — two ways

---

### DIGIT: 50 lines of YAML, zero code

```yaml
workflow:
  process:
    name: "Application Processing Workflow"
    code: "PGR67"
    sla: 86400
  states:
    - code: "INIT"
      type: "INITIAL"
      sla: 86400
      actions:
        - code: "APPLY"
          nextState: "PENDINGFORASSIGNMENT"

    - code: "PENDINGFORASSIGNMENT"
      type: "INTERMEDIATE"
      sla: 43200
      actions:
        - code: "ASSIGN"
          nextState: "PENDINGATLME"
        - code: "REJECT"
          nextState: "REJECTED"

    - code: "PENDINGATLME"
      type: "INTERMEDIATE"
      sla: 43200
      actions:
        - code: "RESOLVE"
          nextState: "RESOLVED"
        - code: "REASSIGN"
          nextState: "PENDINGFORREASSIGNMENT"

    - code: "PENDINGFORREASSIGNMENT"
      type: "INTERMEDIATE"
      sla: 43200
      actions:
        - code: "REASSIGN"
          nextState: "PENDINGATLME"

    - code: "REJECTED"
      type: "INTERMEDIATE"
      sla: 43200
      actions:
        - code: "REOPEN"
          nextState: "PENDINGFORASSIGNMENT"
        - code: "RATE"
          nextState: "CLOSEDAFTERREJECTION"

    - code: "RESOLVED"
      type: "INTERMEDIATE"
      sla: 43200
      actions:
        - code: "REOPEN"
          nextState: "PENDINGFORASSIGNMENT"
        - code: "RATE"
          nextState: "CLOSEDAFTERRESOLUTION"

    - code: "CLOSEDAFTERREJECTION"
      type: "TERMINAL_FAILURE"
      actions: []

    - code: "CLOSEDAFTERRESOLUTION"
      type: "TERMINAL_SUCCESS"
      actions: []
```

**What you get automatically:**
- ✅ Persistent state per complaint (database-backed)
- ✅ RBAC enforcement per action (from process definition)
- ✅ SLA tracking and escalation
- ✅ Audit trail retained indefinitely
- ✅ `GET /process/_search?state=PENDINGATLME` returns all complaints in that state
- ✅ Add a new state = add 6 lines to this file

---

### n8n: 1,019 lines of JavaScript, 28 nodes — still incomplete

**`graph_based.json` — the best possible n8n attempt:**

```
Nodes: 28
  Code nodes (logic):         21
  Infrastructure nodes:        7  (webhook, switch, merge, respond)

State nodes:                  11  (should be 8 — duplicated because n8n has no loops)
  PENDINGFORASSIGNMENT ×  3       ← REOPEN from REJECTED loops back
                                  ← REOPEN from RESOLVED loops back
  PENDINGATLME         ×  2       ← REASSIGN from PENDINGFORREASSIGNMENT loops back

Action nodes:                 10
JavaScript lines:          1,019
```

**What is still missing after 1,019 lines:**
- ❌ No persistent state — complaint's current state lives in execution RAM, gone when execution ends
- ❌ No queryable state — cannot answer "how many complaints are in PENDINGATLME right now?"
- ❌ No RBAC enforcement — roles are listed in code but JWT is never checked
- ❌ No SLA enforcement — slaMs is a data field, nothing triggers on breach
- ❌ Audit trail deleted after 14 days (n8n default pruning)
- ❌ Loops impossible — forced to duplicate state nodes for every cycle in the workflow

---

## The numbers

| | DIGIT YAML | n8n (best attempt) |
|---|---|---|
| Lines to define the workflow | **50** | **1,019** |
| Unique states | **8** | **11** (3 duplicated because no loops) |
| Lines of code written | **0** | **1,019** |
| Persistent state | ✅ engine-owned | ❌ lost when execution ends |
| RBAC enforcement | ✅ config-driven | ❌ caller-controlled (no JWT check) |
| SLA enforcement | ✅ automatic escalation | ❌ field exists, nothing acts on it |
| Query by state | ✅ indexed API | ❌ O(n) scan of execution payloads |
| Audit retention | ✅ indefinite | ❌ 14 days default, unindexed |
| Add a new state | ✅ 6 lines YAML | ❌ 2+ nodes, rewire, duplicate for each loop, migrate in-flight |
| "Add Postgres" fix | ✅ already has it | ❌ you've reimplemented the workflow service in SQL |

---

## The one sentence

> "The YAML **is** the workflow engine.  
> n8n is asking you to rewrite that engine in JavaScript — worse, for every workflow, every time."

---

## The live proof (run during demo)

After importing and running `graph_based.json` for two complaints:

```bash
# Complaint 1 — created and now in PENDINGFORASSIGNMENT
# Complaint 2 — created and now in PENDINGATLME

# Question: how many complaints are in PENDINGATLME right now?
# Answer in DIGIT:
curl "http://digit/egov-wf/process/_search?businessService=PGR&state=PENDINGATLME"
# → returns list immediately

# Answer in n8n:
# → Go to Executions panel
# → No filter for "currentState"
# → Click into each execution individually
# → Cannot be done programmatically
```

**The state does not exist in n8n. It exists only in the execution data of finished runs, which are not indexed by business entity.**

---

## The "just add Postgres" counter

The most common pushback is: *"add a Postgres node to store state after each transition."*

Follow that to its conclusion:

| What you add | What it means |
|---|---|
| Postgres write after every Code node | You are building DIGIT's state store manually |
| Postgres read at workflow start | You are rebuilding DIGIT's `process/_search` query |
| Role + state validation queries | You are reimplementing DIGIT's RBAC engine in SQL |
| SLA cron job | You are rebuilding DIGIT's SLA escalation scheduler |
| State query API endpoint | You are rebuilding DIGIT's `process/_search` REST API |

**You have not replaced the workflow service. You have reimplemented it — in n8n Code nodes and raw SQL — with no YAML configuration, no upgrade path, and none of the battle-tested edge case handling.**
