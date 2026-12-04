#!/usr/bin/env bash
# bootstrap-repo-cla.sh — Idempotently enforces the CLA Required ruleset and
# caller workflows on any public repository in soleur-ai.
#
# Usage: bash scripts/bootstrap-repo-cla.sh soleur-ai/<repo>
# Env:   DRY_RUN=true to report only without mutating.

set -euo pipefail

if [[ "$#" -lt 1 ]]; then
  echo "usage: $0 <owner/repo>" >&2
  exit 64
fi

REPO="$1"
DRY_RUN="${DRY_RUN:-false}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

default_branch=$(gh api "repos/${REPO}" --jq '.default_branch')

# 1. Ensure `CLA Required` ruleset exists and matches canonical definition.
existing_id=$(gh api "repos/${REPO}/rulesets" --jq '.[] | select(.name == "CLA Required") | .id' | head -1 || true)
if [[ -z "$existing_id" ]]; then
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[dry-run] Would create 'CLA Required' ruleset on ${REPO}"
  else
    gh api "repos/${REPO}/rulesets" -X POST --input "${ROOT_DIR}/templates/ruleset-cla-required.json" >/dev/null
    echo "[ok] Created 'CLA Required' ruleset on ${REPO}"
  fi
else
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[dry-run] Would reconcile 'CLA Required' ruleset on ${REPO} (id=${existing_id})"
  else
    gh api "repos/${REPO}/rulesets/${existing_id}" -X PUT --input "${ROOT_DIR}/templates/ruleset-cla-required.json" >/dev/null
    echo "[ok] Reconciled 'CLA Required' ruleset on ${REPO} (id=${existing_id})"
  fi
fi

# 2. Ensure caller workflows exist on default branch; if missing, open bootstrap PR.
missing=false
for wf in cla.yml cla-evidence.yml; do
  if ! gh api "repos/${REPO}/contents/.github/workflows/${wf}?ref=${default_branch}" >/dev/null 2>&1; then
    missing=true
  fi
done

if [[ "$missing" == "false" ]]; then
  echo "[ok] Both CLA caller workflows present on ${REPO}@${default_branch}"
  exit 0
fi

if [[ "$DRY_RUN" == "true" ]]; then
  echo "[dry-run] Would open bootstrap PR adding CLA caller workflows on ${REPO}"
  exit 0
fi

BRANCH="chore/bootstrap-cla-checks"
open_pr=$(gh pr list --repo "${REPO}" --head "${BRANCH}" --state open --json url --jq '.[0].url // empty')
if [[ -n "$open_pr" ]]; then
  echo "[ok] Bootstrap PR already open on ${REPO}: ${open_pr}"
  exit 0
fi

base_sha=$(gh api "repos/${REPO}/git/ref/heads/${default_branch}" --jq '.object.sha')
gh api "repos/${REPO}/git/refs" -X POST -f ref="refs/heads/${BRANCH}" -f sha="${base_sha}" >/dev/null 2>&1 || true

for wf in cla.yml cla-evidence.yml; do
  b64=$(base64 -w 0 < "${ROOT_DIR}/templates/${wf}")
  existing_sha=$(gh api "repos/${REPO}/contents/.github/workflows/${wf}?ref=${BRANCH}" --jq '.sha // empty' 2>/dev/null || true)
  if [[ -n "$existing_sha" ]]; then
    gh api "repos/${REPO}/contents/.github/workflows/${wf}" -X PUT \
      -f message="ci(cla): add ${wf} caller workflow" \
      -f branch="${BRANCH}" \
      -f sha="${existing_sha}" \
      -f content="${b64}" >/dev/null
  else
    gh api "repos/${REPO}/contents/.github/workflows/${wf}" -X PUT \
      -f message="ci(cla): add ${wf} caller workflow" \
      -f branch="${BRANCH}" \
      -f content="${b64}" >/dev/null
  fi
done

pr_url=$(gh pr create --repo "${REPO}" --base "${default_branch}" --head "${BRANCH}" \
  --title "ci(cla): enforce Individual CLA v1.1 and off-site R2 evidence checks" \
  --body "Automated bootstrap from \`soleur-ai/.github\` adding the org-wide CLA caller workflows (\`.github/workflows/cla.yml\` and \`.github/workflows/cla-evidence.yml\`).")
echo "[ok] Opened bootstrap PR on ${REPO}: ${pr_url}"
