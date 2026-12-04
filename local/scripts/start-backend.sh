#!/usr/bin/env bash
# Step 2: Build common-lib and start all Java services
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$LOCAL_DIR/.." && pwd)"

if [[ ! -f "$LOCAL_DIR/.env" ]]; then
  echo "Run ./scripts/start-infra.sh first and create local/.env"
  exit 1
fi

# Load secrets into this shell for child Maven processes
set -a
source "$LOCAL_DIR/.env"
set +a

export LOCAL_CONFIG_PATH="$LOCAL_DIR/config"
export CONFIG_SERVER_URL="http://localhost:8888"

echo "Building common-lib..."
cd "$ROOT_DIR/common-lib"
mvn install -DskipTests -q

SERVICES=(
  "discovery-service:8761"
  "config-service:8888"
  "account-service:9050"
  "workspace-service:9020"
  "intelligence-service:9030"
  "api-gateway:8080"
)

PIDS=()
LOG_DIR="$LOCAL_DIR/logs"
mkdir -p "$LOG_DIR"

cleanup() {
  echo ""
  echo "Stopping backend services..."
  for pid in "${PIDS[@]}"; do
    kill "$pid" 2>/dev/null || true
  done
}
trap cleanup EXIT INT TERM

start_service() {
  local name="$1"
  local port="$2"
  local extra_env="${3:-}"

  echo "Starting $name (port $port)..."
  cd "$ROOT_DIR/$name"

  if [[ "$name" == "config-service" ]]; then
  env SPRING_PROFILES_ACTIVE=local,native LOCAL_CONFIG_PATH="$LOCAL_CONFIG_PATH" \
    mvn spring-boot:run -q >"$LOG_DIR/$name.log" 2>&1 &
  else
  env $extra_env mvn spring-boot:run -q >"$LOG_DIR/$name.log" 2>&1 &
  fi

  PIDS+=($!)
}

start_service "discovery-service" "8761"
sleep 8

start_service "config-service" "8888"
echo "Waiting for config-server..."
for i in {1..30}; do
  if curl -sf "http://localhost:8888/actuator/health" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

start_service "account-service" "9050" \
  "AI_API_KEY=$AI_API_KEY JWT_SECRET=$JWT_SECRET STRIPE_API_KEY=${STRIPE_API_KEY:-sk_test_local_dev_not_used} STRIPE_WEBHOOK_SECRET=${STRIPE_WEBHOOK_SECRET:-whsec_local_dev_not_used} MINIO_ROOT_USER=$MINIO_ROOT_USER MINIO_ROOT_PASSWORD=$MINIO_ROOT_PASSWORD"

start_service "workspace-service" "9020" \
  "JWT_SECRET=$JWT_SECRET MINIO_ROOT_USER=$MINIO_ROOT_USER MINIO_ROOT_PASSWORD=$MINIO_ROOT_PASSWORD"

start_service "intelligence-service" "9030" \
  "AI_API_KEY=$AI_API_KEY AI_BASE_URL=${AI_BASE_URL:-http://localhost:11434/v1} AI_MODEL=${AI_MODEL:-qwen2.5-coder:7b} JWT_SECRET=$JWT_SECRET"

start_service "api-gateway" "8080" "JWT_SECRET=$JWT_SECRET"

echo ""
echo "Backend services starting. Logs: $LOG_DIR/"
echo "Waiting for API gateway..."
for i in {1..60}; do
  if curl -sf "http://localhost:8080/actuator/health" >/dev/null 2>&1; then
    echo "✅ API gateway ready at http://localhost:8080"
    break
  fi
  sleep 3
done

echo ""
echo "Start preview proxy (required for Run Preview):"
echo "  cd local/scripts && ./start-preview-proxy.sh"
echo ""
echo "Start frontend:"
echo "  cd project_companion/project-companion"
echo "  cp .env.example .env   # if not done"
echo "  npm install && npm run dev"
echo ""
echo "Press Ctrl+C to stop all Java services."

wait
