#!/usr/bin/env bash
# Wildcard preview proxy — routes project-N.localhost:8090 to Vite dev servers via Redis
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROXY_DIR="$(cd "$SCRIPT_DIR/../../k8s/proxy" && pwd)"

cd "$PROXY_DIR"
if [[ ! -d node_modules ]]; then
  npm install
fi

export REDIS_URL="${REDIS_URL:-redis://localhost:6379}"
export PORT="${PORT:-8090}"

echo "Preview proxy on http://localhost:${PORT}"
echo "Example preview URL: http://project-2.localhost:${PORT}"
node index.js
