#!/usr/bin/env bash
# Emits a JSON fingerprint of the measurement host and toolchain.
set -euo pipefail

python3 - <<'PY'
import datetime
import json
import os
import platform
import subprocess


def run(command):
    try:
        return subprocess.check_output(command, shell=True, text=True).strip()
    except Exception:
        return "unknown"


data = {
    "captured_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "host": {
        "os": platform.platform(),
        "kernel": platform.release(),
        "architecture": platform.machine(),
        "cpu_model": run("grep -m1 'model name' /proc/cpuinfo | cut -d: -f2"),
        "logical_cpus": os.cpu_count(),
        "memory": run("free -h | awk '/^Mem:/ {print $2}'"),
        "swap": run("free -h | awk '/^Swap:/ {print $2}'"),
    },
    "toolchain": {
        "docker": run("docker version --format '{{.Server.Version}}'"),
        "compose": run("docker compose version --short"),
        "postgres_image": "postgres:17-alpine",
        "k6_image": os.environ.get("K6_IMAGE", "grafana/k6:latest"),
    },
    "limits": {
        "framework_cpus": os.environ.get("FRAMEWORK_CPUS", "2.0"),
        "framework_memory": os.environ.get("FRAMEWORK_MEMORY", "1G"),
        "postgres_max_connections": 20,
        "runs": os.environ.get("RUNS", "3"),
        "vu_low": os.environ.get("VU_LOW", "100"),
        "vu_high": os.environ.get("VU_HIGH", "500"),
        "duration_seconds": os.environ.get("DURATION_SECONDS", "30"),
        "warmup_seconds": os.environ.get("WARMUP_SECONDS", "10"),
    },
}
print(json.dumps(data, indent=2))
PY
