---
title: Health checks
description: "Liveness and readiness for Jetleaf apps: what each probe should answer, a controller that implements them, and the failure modes they cause when they are wrong."
---

# Health checks

A platform needs to know two different things about a process:

- **Is it alive?** If not, restart it.
- **Can it serve traffic?** If not, take it out of rotation but leave it running.

Conflating them is the most common production outage: a liveness probe that checks the database restarts every healthy pod when the database blips.

Jetleaf does not expose actuator HTTP endpoints. You write the controllers.

## Liveness

The liveness answer is about the process, not its dependencies. It should be cheap, local and almost always `UP`.

If it fails, the platform kills the pod. That is the right response to a deadlock or a crashed isolate, and the wrong response to a slow database.

## Readiness

The readiness answer is about the ability to serve. It may check the database, a broker, or a migration that must finish first. If it fails, the platform stops routing traffic to the pod without restarting it.

During startup, readiness should be `DOWN` until the context is ready and migrations are done.

## A controller

```dart title="lib/health_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController()
class HealthController {
  final DatabaseClient _client;

  HealthController(this._client);

  @GetMapping(path: '/health/live')
  Map<String, String> live() => {'status': 'UP'};

  @GetMapping(path: '/health/ready')
  Future<ResponseBody<Map<String, String>>> ready() async {
    try {
      await _client.execute('SELECT 1');
      return ResponseBody.of(HttpStatus.OK, {'status': 'UP'});
    } catch (_) {
      return ResponseBody.of(HttpStatus.SERVICE_UNAVAILABLE, {
        'status': 'DOWN',
        'reason': 'database',
      });
    }
  }
}
```

A document client has no `SELECT 1`. Use a cheap ping or count instead.

Keep the body small and free of stack traces, connection strings or host names.

## Probe configuration

```yaml title="k8s/deployment.yaml"
readinessProbe:
  httpGet:
    path: /health/ready
    port: 8080
  periodSeconds: 10
  timeoutSeconds: 2
  failureThreshold: 3
livenessProbe:
  httpGet:
    path: /health/live
    port: 8080
  initialDelaySeconds: 10
  periodSeconds: 10
  failureThreshold: 3
```

Use a `startupProbe` instead of a long `initialDelaySeconds` when startup time varies, so a slow migration does not count as a liveness failure.

## Protecting the endpoints

- Put them on an internal port or path that the ingress does not expose.
- Do not require authentication from the probe, but do not publish them to the internet either.
- Return no version, build path or environment detail.

## Common mistakes

| Mistake | Consequence | Fix |
| --- | --- | --- |
| Liveness checks the database | Cascading restarts during a DB outage | Check a local invariant |
| Readiness always returns `UP` | Traffic reaches a pod that cannot serve | Check the critical dependency |
| Readiness checks every optional service | The whole fleet leaves rotation | Check only what is required |
| Probes hit a slow endpoint | Timeouts and flapping | Keep them cheap |
| Probe path is public | Information disclosure | Restrict it |
| No startup probe | Slow starts are killed | Add one |
| Auth required for probes | Probes fail with 401 | Allow the probe path |

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| All pods restart together | Liveness depends on a shared dependency | Make liveness local |
| No traffic after deploy | Readiness never passes | Check the dependency or path |
| Requests fail during rollout | No readiness drain on shutdown | Add a preStop delay |
| Probe returns 404 | Wrong path or context path | Include `server.context-path` |
| Probe times out | Handler is slow | Make the check cheap |
| Healthy pod is marked down | Wrong port or scheme | Check the Service target port |

For the deployment side see [Cloud deployment](./cloud.md).
