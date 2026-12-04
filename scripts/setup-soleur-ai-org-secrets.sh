#!/usr/bin/env bash
# setup-soleur-ai-org-secrets.sh — Staged one-shot bootstrapper to wire the 3
# required organization Actions secrets on `soleur-ai` without ever echoing a
# secret value to stdout or logs.
#
# Prerequisites:
#   1. `gh auth refresh -h github.com -s admin:org` (needed to write org secrets)
#   2. `doppler` CLI authenticated with access to standalone project `soleur-cla-evidence`
#   3. A GitHub App installed on `soleur-ai` (all repositories) with permissions:
#        - Contents: Read & write
#        - Pull requests: Read & write
#        - Administration: Read & write (for org-cla-guard rulesets)
#        - Workflows: Read & write (for org-cla-guard bootstrap PRs)
#
# Usage:
#   bash scripts/setup-soleur-ai-org-secrets.sh --app-id <ID> --app-key-file <path.pem> [--apply]

set -euo pipefail

APP_ID=""
APP_KEY_FILE=""
APPLY=false

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --app-id) APP_ID="$2"; shift 2 ;;
    --app-key-file) APP_KEY_FILE="$2"; shift 2 ;;
    --apply) APPLY=true; shift ;;
    *) echo "Unknown arg: $1" >&2; exit 64 ;;
  esac
done

if [[ -z "$APP_ID" || -z "$APP_KEY_FILE" ]]; then
  echo "Usage: $0 --app-id <GITHUB_APP_ID> --app-key-file <PRIVATE_KEY_PEM> [--apply]" >&2
  exit 64
fi

if [[ ! -r "$APP_KEY_FILE" ]]; then
  echo "Cannot read private key file: $APP_KEY_FILE" >&2
  exit 66
fi

echo "=== Preflight ==="
doppler secrets --project soleur-cla-evidence --config prd --only-names >/dev/null
echo "[ok] Isolated Doppler project soleur-cla-evidence/prd reachable (4 R2 CLA vars only)"

if ! gh api orgs/soleur-ai/actions/secrets >/dev/null 2>&1; then
  echo "[!] Your gh token lacks admin:org scope. Run:" >&2
  echo "    gh auth refresh -h github.com -s admin:org" >&2
  exit 1
fi
echo "[ok] gh CLI has admin:org access on soleur-ai"

if [[ "$APPLY" != "true" ]]; then
  echo ""
  echo "Dry-run complete. Re-run with --apply to:"
  echo "  1. Mint a read-only Doppler service token on soleur-cla-evidence/prd -> soleur-ai org secret DOPPLER_TOKEN_CLA (visibility=all)"
  echo "  2. Set soleur-ai org secret SOLEUR_CLA_APP_ID (visibility=all)"
  echo "  3. Set soleur-ai org secret SOLEUR_CLA_APP_PRIVATE_KEY from $APP_KEY_FILE (visibility=all)"
  echo "  4. Dispatch soleur-ai/.github org-cla-guard.yml"
  exit 0
fi

token_name="soleur-ai-org-cla-$(date -u +%Y%m%d%H%M%S)"
doppler configs tokens create "$token_name" \
  --project soleur-cla-evidence --config prd --access read --plain \
  | gh secret set DOPPLER_TOKEN_CLA --org soleur-ai --visibility all
echo "[ok] Set org secret DOPPLER_TOKEN_CLA on soleur-ai (token=$token_name)"

printf '%s' "$APP_ID" | gh secret set SOLEUR_CLA_APP_ID --org soleur-ai --visibility all
echo "[ok] Set org secret SOLEUR_CLA_APP_ID on soleur-ai"

gh secret set SOLEUR_CLA_APP_PRIVATE_KEY --org soleur-ai --visibility all < "$APP_KEY_FILE"
echo "[ok] Set org secret SOLEUR_CLA_APP_PRIVATE_KEY on soleur-ai"

gh workflow run org-cla-guard.yml --repo soleur-ai/.github
echo "[ok] Dispatched org-cla-guard.yml on soleur-ai/.github"
