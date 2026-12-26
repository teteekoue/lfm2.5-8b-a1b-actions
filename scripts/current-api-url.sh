#!/usr/bin/env bash
set -euo pipefail

repo="teteekoue/lfm2.5-8b-a1b-actions"

if ! command -v gh >/dev/null 2>&1; then
  echo "GitHub CLI (gh) est requis." >&2
  exit 1
fi

if ! gh auth status --hostname github.com >/dev/null 2>&1; then
  echo "Connecte-toi avec gh auth login, puis relance ce script." >&2
  exit 1
fi

deployment_id=$(gh api "repos/$repo/deployments?environment=llama-api&per_page=1" --jq '.[0].id // empty')
if [ -z "$deployment_id" ]; then
  echo "Aucun déploiement llama-api trouvé." >&2
  exit 1
fi

api_url=$(gh api "repos/$repo/deployments/$deployment_id/statuses?per_page=10" \
  --jq '.[0] | select(.state == "in_progress") | .environment_url // empty')
if [ -z "$api_url" ]; then
  echo "Aucune API llama-api n'est actuellement en ligne." >&2
  exit 1
fi

if [[ ! "$api_url" =~ ^https://[a-z0-9-]+\.trycloudflare\.com$ ]]; then
  echo "L'URL de déploiement retournée n'a pas le format Cloudflare attendu." >&2
  exit 1
fi

printf '%s\n' "$api_url"
