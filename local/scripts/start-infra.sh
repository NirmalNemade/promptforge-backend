#!/usr/bin/env bash
# Step 1: Start Postgres, Redis, MinIO, and Kafka (Redpanda)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$LOCAL_DIR"

if [[ ! -f .env ]]; then
  echo "⚠️  No .env file found. Copying from .env.example..."
  cp .env.example .env
  echo "   Edit local/.env and set AI_API_KEY and JWT_SECRET, then run this again."
  exit 1
fi

echo "Starting infrastructure containers..."
mkdir -p data/postgres data/minio data/redpanda
chmod 777 data/redpanda  # Redpanda needs write access as non-root in container

docker compose --env-file .env up -d

echo ""
echo "Waiting for Postgres..."
until docker exec lovable-postgres pg_isready -U user -d postgres >/dev/null 2>&1; do
  sleep 2
done

echo "Seeding free plan..."
docker exec -i lovable-postgres psql -U user -d lovable-account-db < "$LOCAL_DIR/postgres/seed-account.sql"

echo "✅ Infrastructure is up:"
echo "   Postgres  → localhost:9010  (user/password)"
echo "   Redis     → localhost:6379  (use existing instance or uncomment in docker-compose)"
echo "   MinIO     → localhost:9000  (console: :9001)"
echo "   Kafka API → localhost:29092"
echo ""
echo "Next: run ./scripts/start-backend.sh"
