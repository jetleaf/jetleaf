#!/usr/bin/env bash
# Reproducible benchmark orchestrator.
# Builds each framework, measures cold start and memory, warms up, runs the
# four k6 workloads at two load levels, and writes raw artifacts + SUMMARY.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

FRAMEWORKS=(
  jetleaf
  go-gin
  fastapi
  aspnet-core
  nestjs-node
  nestjs-bun
)

TESTS=(01-plaintext 02-json-validation 03-db-read 04-db-write-tx)
RUNS="${RUNS:-3}"
VU_LOW="${VU_LOW:-100}"
VU_HIGH="${VU_HIGH:-500}"
DURATION_SECONDS="${DURATION_SECONDS:-30}"
WARMUP_SECONDS="${WARMUP_SECONDS:-10}"
COLD_START_TIMEOUT_SECONDS="${COLD_START_TIMEOUT_SECONDS:-120}"
BASE_URL="${BASE_URL:-http://localhost:8080}"
K6_IMAGE="${K6_IMAGE:-grafana/k6:latest}"

RAW="$ROOT/results/raw"
CHARTS="$ROOT/results/charts"
mkdir -p "$RAW" "$CHARTS"

CURRENT_FRAMEWORK=""
cleanup() {
  if [[ -n "$CURRENT_FRAMEWORK" ]]; then
    docker compose --profile "$CURRENT_FRAMEWORK" stop "$CURRENT_FRAMEWORK" >/dev/null 2>&1 || true
    docker compose --profile "$CURRENT_FRAMEWORK" rm -f "$CURRENT_FRAMEWORK" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

preflight() {
  for tool in docker curl awk python3; do
    command -v "$tool" >/dev/null 2>&1 || { echo "Missing required tool: $tool" >&2; exit 1; }
  done
  docker compose version >/dev/null 2>&1 || { echo "Docker Compose v2 is required" >&2; exit 1; }
  [[ -f db/init.sql ]] || { echo "Missing db/init.sql" >&2; exit 1; }
  for test in "${TESTS[@]}"; do
    [[ -f "k6/${test}.js" ]] || { echo "Missing k6/${test}.js" >&2; exit 1; }
  done
}

start_postgres() {
  echo "Starting PostgreSQL..."
  docker compose up -d postgres >/dev/null
  local deadline=$((SECONDS + 60))
  until [[ "$(docker inspect -f '{{.State.Health.Status}}' jetleaf-benchmarks-postgres 2>/dev/null || true)" == "healthy" ]]; do
    if (( SECONDS > deadline )); then
      echo "PostgreSQL failed to become healthy" >&2
      exit 1
    fi
    sleep 1
  done
}

measure_cold_start() {
  local fw="$1"
  local start end
  start=$(date +%s%3N)
  docker compose --profile "$fw" up -d "$fw" >/dev/null
  local deadline=$((SECONDS + COLD_START_TIMEOUT_SECONDS))
  until curl -fsS --max-time 1 "$BASE_URL/api/v1/ping" >/dev/null 2>&1; do
    if (( SECONDS > deadline )); then
      echo "TIMEOUT" > "$RAW/${fw}_cold_start.timeout"
      echo "999999"
      return 1
    fi
    sleep 0.01
  done
  end=$(date +%s%3N)
  echo $((end - start))
}

sample_memory() {
  local container_id="$1"
  local output="$2"
  local count="$3"
  : > "$output"
  for ((i = 0; i < count; i++)); do
    docker stats --no-stream --format '{{.MemUsage}}' "$container_id" 2>/dev/null \
      | awk '{print $1}' >> "$output" || true
    if (( i + 1 < count )); then sleep 1; fi
  done
}

sample_memory_loop() {
  local container_id="$1"
  local output="$2"
  : > "$output"
  while true; do
    docker stats --no-stream --format '{{.MemUsage}}' "$container_id" 2>/dev/null \
      | awk '{print $1}' >> "$output" || true
    sleep 1
  done
}

run_k6() {
  local script="$1"
  local vus="$2"
  local duration="$3"
  local export_file="$4"
  docker run --rm --network host \
    -e "BASE_URL=$BASE_URL" \
    -v "$ROOT/k6:/k6:ro" \
    -v "$RAW:/results" \
    "$K6_IMAGE" run \
      --vus "$vus" \
      --duration "${duration}s" \
      --summary-export="/results/$export_file" \
      "/k6/${script}.js"
}

echo "=== Benchmark preflight ==="
preflight
start_postgres
bash "$ROOT/report/environment.sh" > "$RAW/environment.json"
: > "$RAW/metrics.log"

for fw in "${FRAMEWORKS[@]}"; do
  echo ""
  echo "=== Benchmarking $fw ==="
  CURRENT_FRAMEWORK="$fw"

  if [[ ! -d "frameworks/$fw" ]]; then
    echo "SKIP $fw: frameworks/$fw does not exist yet"
    echo -e "$fw\tSKIP\tno implementation" >> "$RAW/metrics.log"
    CURRENT_FRAMEWORK=""
    continue
  fi

  echo "Building image..."
  docker compose --profile "$fw" build --quiet "$fw"

  IMAGE="jetleaf-benchmarks-${fw}:latest"
  IMAGE_SIZE=$(docker image inspect --format '{{.Size}}' "$IMAGE")
  IMAGE_DIGEST=$(docker image inspect --format '{{index .RepoDigests 0}}' "$IMAGE" 2>/dev/null || echo "local-only")

  echo "Measuring cold start..."
  if ! COLD_START=$(measure_cold_start "$fw"); then
    echo "Cold start failed for $fw; skipping"
    echo -e "$fw\tFAIL\tcold-start-timeout" >> "$RAW/metrics.log"
    cleanup
    CURRENT_FRAMEWORK=""
    continue
  fi

  CONTAINER_ID=$(docker compose --profile "$fw" ps -q "$fw")
  if [[ -z "$CONTAINER_ID" ]]; then
    echo "No container found for $fw" >&2
    echo -e "$fw\tFAIL\tno-container" >> "$RAW/metrics.log"
    cleanup
    CURRENT_FRAMEWORK=""
    continue
  fi

  sample_memory "$CONTAINER_ID" "$RAW/${fw}_idle_memory.txt" 3
  IDLE_MEM=$(tail -n 1 "$RAW/${fw}_idle_memory.txt")

  echo "Warming up (${WARMUP_SECONDS}s)..."
  run_k6 01-plaintext 50 "$WARMUP_SECONDS" "${fw}_warmup.json" >/dev/null 2>&1 || true

  for run in $(seq 1 "$RUNS"); do
    for test in "${TESTS[@]}"; do
      for vu in "$VU_LOW" "$VU_HIGH"; do
        echo "Run $run | $test | ${vu} VU"
        EXPORT="${fw}_run${run}_${test}_${vu}vu.json"
        if [[ "$vu" == "$VU_HIGH" ]]; then
          sample_memory_loop "$CONTAINER_ID" "$RAW/${fw}_${test}_peak_memory.txt" &
          SAMPLER_PID=$!
        fi
        run_k6 "$test" "$vu" "$DURATION_SECONDS" "$EXPORT" \
          > "$RAW/${fw}_run${run}_${test}_${vu}vu.log" 2>&1 || true
        if [[ -n "${SAMPLER_PID:-}" ]]; then
          kill "$SAMPLER_PID" 2>/dev/null || true
          wait "$SAMPLER_PID" 2>/dev/null || true
          SAMPLER_PID=""
        fi
      done
    done
  done

  PEAK_MEM=$(awk '{gsub(/[^0-9.]/, ""); if ($1+0 > max) max=$1+0} END {print max}' \
    "$RAW"/${fw}_*_peak_memory.txt 2>/dev/null || echo 0)

  echo -e "$fw\t$IMAGE_SIZE\t$IMAGE_DIGEST\t${COLD_START}ms\t$IDLE_MEM\t${PEAK_MEM}MiB" >> "$RAW/metrics.log"
  echo "$fw | image=$IMAGE_SIZE | cold=${COLD_START}ms | idle=$IDLE_MEM | peak=${PEAK_MEM}MiB"

  cleanup
  CURRENT_FRAMEWORK=""
done

echo ""
echo "=== Generating SUMMARY.md ==="
python3 "$ROOT/report/summarize.py" "$ROOT"
echo "Done. Raw artifacts: $RAW"
