#!/usr/bin/env bash
# Launches all agents locally and registers them with the host agent.
set -euo pipefail

BASE_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOST_PORT=8080

# name:port:id  — keep in sync with docker-compose.yml
AGENTS=(
  "ComprehensiveReceiptAgent:8082:101"
  "CSAgent:8083:102"
  "SmartFinancialAdvisorAgent:8084:103"
  "risk_analyzer_agent:8085:104"
  "investment_planner_agent:8086:105"
  "FiMoneyAgent:8090:106"
)

PIDS=()
cleanup() {
  echo "Shutting down..."
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT INT TERM

mkdir -p "$BASE_PATH/logs"

for entry in "${AGENTS[@]}"; do
  IFS=':' read -r name port _ <<< "$entry"
  echo "Starting $name on port $port"
  (cd "$BASE_PATH/agents/$name" && uv run __main__.py --host localhost --port "$port") \
    > "$BASE_PATH/logs/$name.log" 2>&1 &
  PIDS+=($!)
done

echo "Starting host agent on port $HOST_PORT"
(cd "$BASE_PATH/host_agent" && uv run __main__.py --host localhost --port "$HOST_PORT") \
  > "$BASE_PATH/logs/host_agent.log" 2>&1 &
PIDS+=($!)

# Poll instead of sleeping a fixed 50s
echo -n "Waiting for host agent"
for _ in {1..60}; do
  if curl -fsS "http://localhost:$HOST_PORT/health" > /dev/null 2>&1; then
    echo " — up."
    break
  fi
  echo -n "."
  sleep 1
done

if ! curl -fsS "http://localhost:$HOST_PORT/health" > /dev/null 2>&1; then
  echo "Host agent never became reachable. Check logs/host_agent.log" >&2
  exit 1
fi

for entry in "${AGENTS[@]}"; do
  IFS=':' read -r name port id <<< "$entry"
  payload="{\"id\":\"$id\",\"jsonrpc\":\"2.0\",\"method\":\"agent/register\",\"params\":\"localhost:$port\"}"
  if curl -fsS -X POST "http://localhost:$HOST_PORT/agent/register" \
      -H "Content-Type: application/json" -d "$payload" > /dev/null; then
    echo "Registered $name (port $port)"
  else
    echo "Failed to register $name (port $port)" >&2
  fi
done

echo "All services running. Ctrl-C to stop."
wait
