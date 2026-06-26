#!/bin/bash
# Live demo test commands — run these during the presentation
# n8n must be running: `n8n start`

N8N="http://localhost:5678"
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}=== STEP 1: Create complaint (trigger graph-based workflow) ===${NC}"
echo "Replace WEBHOOK_PATH with the actual path from n8n webhook node"
echo ""

# After importing graph_based.json and activating it, get the webhook URL from the node
# It will look like: http://localhost:5678/webhook/some-id

WEBHOOK_URL="${N8N}/webhook/workflow/execute"   # from graph_based.json webhook node

curl -s -X POST "$WEBHOOK_URL" \
  -H "Content-Type: application/json" \
  -d '{
    "businessId": "COMPLAINT-001",
    "tenantId": "pb.amritsar",
    "citizenId": "citizen-xyz",
    "channel": "WEB",
    "runtime": {
      "user": "citizen-xyz",
      "role": "CITIZEN"
    }
  }' | python3 -m json.tool 2>/dev/null || echo "(webhook not active - import and activate graph_based.json first)"

echo ""
echo -e "${RED}=== NOW TRY TO ANSWER: What state is COMPLAINT-001 in? ===${NC}"
echo "Go to n8n UI → Executions → try to filter by business state"
echo "You cannot. The filter options are: Status, Date, Workflow name."
echo "Business state is NOT an n8n concept."
echo ""

echo -e "${RED}=== Query that DIGIT handles instantly but n8n cannot ===${NC}"
cat <<'EOF'
# This query is trivial in DIGIT:
curl "http://digit/egov-workflow-v2/egov-wf/process/_search?businessService=PGR&state=PENDINGFORASSIGNMENT"

# In n8n: there is no equivalent.
# The state exists only in the execution data of individual runs.
# You would need to build a separate database and query it yourself.
EOF

echo ""
echo -e "${BLUE}=== ACT: Show the 14-day pruning setting ===${NC}"
echo "In n8n settings, or:"
echo "  EXECUTIONS_DATA_MAX_AGE=336 (hours = 14 days, the default)"
echo ""
echo "Government audit trail requirement: 7 years"
echo "n8n default retention:             14 days"
echo ""

echo -e "${BLUE}=== ACT: Attempt invalid transition (wrong role) ===${NC}"
echo "Try RESOLVE action with CITIZEN role (should be LME-only):"
echo "(Requires the workflow to be running and in correct state)"
echo ""
echo "In DIGIT: automatic 403 Forbidden from workflow engine"
echo "In graph_based.json: the check IS there, inside a Code node's JavaScript"
echo "  → but it only works if the complaint is already at the right node in the DAG"
echo "  → and the DAG has no memory of where complaint-001 currently is"
