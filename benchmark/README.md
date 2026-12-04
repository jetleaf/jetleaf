# Jetleaf Benchmarks

Reproducible, open-source comparison of backend frameworks on identical hardware, identical workloads, and identical resource limits.

This directory lives inside the `jetleaf/` repository and benchmarks the framework on identical hardware, workloads, and resource limits.

Full methodology, risks, phases, and definition of done: `../roadmap/jetleaf_benchmark.md`.

## Status: Phase 1 complete; Jetleaf implementation complete

The shared infrastructure is ready:

- `docker-compose.yml` — PostgreSQL 17 plus ten framework profiles with identical 2 vCPU / 1 GiB limits.
- `db/init.sql` — schema, indexes, and 10,000 deterministic user rows.
- `k6/` — four standardized load scripts plus shared helpers.
- `run-benchmarks.sh` — one-command build, cold-start, warmup, load, memory sampling, and aggregation.
- `report/summarize.py` — generates `SUMMARY.md` and chart CSV from raw k6 JSON.
- `report/environment.sh` — records host and toolchain fingerprint.
- `report/CHECKLIST.md` — mandatory fairness review per framework.

The Jetleaf reference implementation is in `frameworks/jetleaf/` (four real endpoints, injected services, and a bounded 20-connection PostgreSQL pool). Other framework implementations are not yet present; the runner records `SKIP` for missing directories rather than failing silently.

## Reproduce

On a clean Linux host (4 vCPU / 8 GiB, swap disabled):

```bash
cp .env.example .env      # optional: tune load levels and timeouts
./run-benchmarks.sh
```

Outputs:

- `results/raw/` — k6 JSON summaries, memory samples, logs, environment fingerprint, metrics log.
- `results/charts/latency.csv` — machine-readable chart data.
- `results/SUMMARY.md` — generated comparison tables.

## Endpoints (exact contract)

| Endpoint | Method | Purpose |
|---|---|---|
| `/api/v1/ping` | GET | DI + routing, no DB |
| `/api/v1/orders/validate` | POST | 12-field JSON, validation, CPU work |
| `/api/v1/users/:id` | GET | indexed PostgreSQL read |
| `/api/v1/audit` | POST | transactional PostgreSQL insert |

Do not publish results until every framework passes `report/CHECKLIST.md`.
