# Soleur-ai Organization Configuration & CLA Infrastructure

This repository holds organization-wide community health files, reusable CLA workflows, the central `cla-signatures` branch (`signatures/cla.json`), and the automated org-wide CLA guard for all public repositories under [`Soleur-ai`](https://github.com/Soleur-ai).

## Architecture

1. **Centralized CLA signature store (`cla-signatures` branch):**
   Every public repository in `Soleur-ai` writes signatures to `Soleur-ai/.github` branch `cla-signatures` (`signatures/cla.json`). Contributors sign the [Individual CLA v1.1](https://soleur.ai/legal/individual-cla/) **once** for the entire `Soleur-ai` organization.
2. **Reusable workflows (`workflow_call`):**
   - `.github/workflows/cla-reusable.yml` — runs `contributor-assistant/github-action` (pinned SHA) against `Soleur-ai/.github` (`cla-signatures`).
   - `.github/workflows/cla-evidence-reusable.yml` — runs the off-site Cloudflare R2 evidence sidecar (`soleur-cla-evidence` bucket, 10-year write-once retention floor, covered by the monthly RFC 3161 FreeTSA timestamping pipeline in `jikig-ai/soleur`).
3. **Automated enforcement for existing and future repos:**
   - `.github/workflows/org-cla-guard.yml` runs daily (and via `workflow_dispatch`) to ensure every non-archived public repository in `Soleur-ai` has:
     - the `CLA Required` branch ruleset requiring `cla-check / cla-check` and `cla-evidence / cla-evidence` on its default branch, and
     - `.github/workflows/cla.yml` + `.github/workflows/cla-evidence.yml` caller workflows (automatically opening a bootstrap PR on any new repo that lacks them).

## Required Organization Secrets (`Soleur-ai`)

| Secret | Scope | Purpose |
|---|---|---|
| `DOPPLER_TOKEN_CLA` | Read-only service token on standalone Doppler project `soleur-cla-evidence` / `prd` (4 R2 vars only — zero inheritance from `soleur/prd`) | Uploads sign-time & allowlist-bypass evidence records to R2 |
| `SOLEUR_CLA_APP_ID` | GitHub App installed on `Soleur-ai` | Mints short-lived tokens for `cla-signatures` writes and `org-cla-guard` |
| `SOLEUR_CLA_APP_PRIVATE_KEY` | Private key for the GitHub App above | Signs installation token requests via `actions/create-github-app-token` |

See `scripts/setup-soleur-ai-org-secrets.sh` for the one-shot setup script.
