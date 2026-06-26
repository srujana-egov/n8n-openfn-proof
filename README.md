# n8n / OpenFn Cannot Replace DIGIT's Workflow Service — Proof

This repository contains all evidence and analysis for why n8n and OpenFn Lightning
cannot replace DIGIT's workflow service as a stateful business process engine.

The proof is built around PGR (Public Grievance Redressal) — a real DIGIT service with
8 states, 10 actions, role-based transitions, SLA enforcement, and loop behaviour.
We built this workflow three different ways in n8n. All three fail for structural reasons.

---

## The Core Argument in One Sentence

> n8n and OpenFn are automation tools. DIGIT's workflow service is a state machine engine.
> They solve different problems. Replacing one with the other is not a configuration choice —
> it requires manually reimplementing the engine in JavaScript and SQL, worse, every time.

---

## Files in This Repository

### Documentation

| File | What it contains |
|---|---|
| [DEMO_SCRIPT.md](DEMO_SCRIPT.md) | Full live demo talk track — 5 acts, all pushback counters, backup challenge questions |
| [COMPARISON.md](COMPARISON.md) | Side-by-side: 50 lines of DIGIT YAML vs 1,019 lines of n8n JavaScript |
| [OPENFN_ADDENDUM.md](OPENFN_ADDENDUM.md) | OpenFn Lightning analysis — same structural gaps, with OpenFn-specific proof |
| [test-commands.sh](test-commands.sh) | curl commands to run live during the demo |

### n8n Workflow Files (import into n8n to run)

All three represent the **same PGR67 workflow** — 8 states, 10 actions, REOPEN loops.

| File | Approach | What it proves |
|---|---|---|
| [01-state-logic-approach.json](n8n-workflows/01-state-logic-approach.json) | Config / Set + Switch nodes | Structurally cannot route by business entity state. 27 nodes, none connected across states. |
| [02-graph-based-approach.json](n8n-workflows/02-graph-based-approach.json) | Code nodes, 1,019 lines JS | Loops force node duplication (11 nodes for 8 states). No persistence. No queryable state. |
| [03-wait-node-approach.json](n8n-workflows/03-wait-node-approach.json) | Wait node, one execution per complaint | Loops hit DAG dead ends. 1,000 complaints = 1,000 undifferentiated "Waiting" executions. |
| [04-abandoned-update-handler.json](n8n-workflows/04-abandoned-update-handler.json) | Abandoned stub | Contains `"Replace me with your logic"` — evidence of a failed attempt |

---

## The PGR Workflow Being Modelled

All three n8n files represent this exact DIGIT workflow definition:

```yaml
businessService: PGR67
businessServiceSla: 432000000   # 120 hours total
states:
  - code: INIT                      sla: 86400    actions: [APPLY → PENDINGFORASSIGNMENT]
  - code: PENDINGFORASSIGNMENT      sla: 43200    actions: [ASSIGN → PENDINGATLME, REJECT → REJECTED]
  - code: PENDINGATLME              sla: 43200    actions: [RESOLVE → RESOLVED, REASSIGN → PENDINGFORREASSIGNMENT]
  - code: PENDINGFORREASSIGNMENT    sla: 43200    actions: [REASSIGN → PENDINGATLME]
  - code: REJECTED                  sla: 43200    actions: [REOPEN → PENDINGFORASSIGNMENT, RATE → CLOSEDAFTERREJECTION]
  - code: RESOLVED                  sla: 43200    actions: [REOPEN → PENDINGFORASSIGNMENT, RATE → CLOSEDAFTERRESOLUTION]
  - code: CLOSEDAFTERREJECTION      terminal
  - code: CLOSEDAFTERRESOLUTION     terminal
```

DIGIT defines this in ~50 lines of YAML. The best n8n attempt needed 1,019 lines of JavaScript
across 28 nodes — and still lacks persistence, queryable state, RBAC enforcement, SLA
enforcement, and a compliant audit trail.

---

## The Six Gaps That Cannot Be Closed in n8n or OpenFn

| Gap | Why it's structural, not fixable |
|---|---|
| **No persistent entity state** | n8n/OpenFn executions are stateless. State lives in execution memory, gone when the run ends. Adding Postgres means reimplementing DIGIT's state store. |
| **No queryable state** | Neither platform indexes executions by business entity state. `GET /complaints?state=PENDINGATLME` cannot be answered without a custom DB. |
| **No loops** | Both platforms use DAGs — directed acyclic graphs. REOPEN requires cycling back to PENDINGFORASSIGNMENT. This is impossible. Every loop forces node duplication. |
| **No RBAC enforcement** | Role checks can be written in Code nodes but are caller-controlled — the caller passes their own `currentState` and `role`. DIGIT's engine rejects invalid transitions with 400. |
| **No SLA enforcement** | SLA values can be stored as data fields. Nothing acts on them. A cron workaround introduces polling blind spots and a second workflow to maintain. |
| **No audit retention** | n8n default: 14 days. OpenFn: configurable, permanently deleted after. Government requirement: 7 years. |

---

## How to Run the Demo

```bash
# 1. Start n8n
n8n start
open http://localhost:5678

# 2. Import workflows (drag and drop each JSON onto the canvas)
#    ~/n8n-openfn-proof/n8n-workflows/01-state-logic-approach.json
#    ~/n8n-openfn-proof/n8n-workflows/02-graph-based-approach.json
#    ~/n8n-openfn-proof/n8n-workflows/03-wait-node-approach.json

# 3. Follow DEMO_SCRIPT.md
```

---

## The Question That Ends the Debate

> "Show me, in n8n or OpenFn, how you answer this query:
> *Give me every complaint currently in PENDINGATLME,
> sorted by time in state, with SLA breach status.*"
>
> In DIGIT: one API call.
> In n8n / OpenFn: impossible without a custom database —
> which means n8n / OpenFn is not managing the workflow. Your database is.
> And at that point, you have rebuilt DIGIT's workflow service from scratch."
