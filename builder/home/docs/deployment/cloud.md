---
title: Cloud deployment
description: "Deploying a Jetleaf executable to a cloud platform: service, job and function shapes, configuration, networking, probes, scaling, logs and shutdown."
---

# Cloud deployment

In the cloud, you do not deploy a framework. You deploy an executable and a platform runs it. Jetleaf's job is to make that executable self-contained and well-behaved: it reads configuration from the environment, starts and stops on the platform's signals, and reports failures through exit codes.

This page maps a Jetleaf application onto the three common platform shapes.

## Three shapes

| Shape | Platform primitive | Jetleaf type |
| --- | --- | --- |
| Long-running service | Deployment, service, container app | `ApplicationType.WEB` |
| Finite job | Job, task, batch run | `ApplicationType.NONE` |
| Scheduled worker | CronJob, scheduler | `NONE` plus `@EnableScheduling` |
| Function | FaaS runtime | `NONE` with a per-invocation context |

Pick the shape from the lifetime of the work, not from the word "cloud".

## Twelve-factor mapping

| Factor | Jetleaf equivalent |
| --- | --- |
| Config | `resources/application.yaml`, profiles, environment |
| Backing services | Pods: database clients, brokers, caches |
| Stateless processes | No durable state in memory; workers coordinate |
| Logs | stdout, optionally `logging.type: json` |
| Disposability | `SIGTERM` handling, short `@PreDestroy` |
| Environment parity | One artifact, many environments |

## The image

Build one image and promote it. The [Containers](./containers.md) page has the Dockerfile. Push it to a registry, then reference it by digest in the platform.

## Configuration and secrets

- Non-secret values: a ConfigMap, platform environment, or a profile file.
- Secrets: the platform's secret store, injected as environment variables.
- The active profile: `--jetleaf.profiles.active=prod` or the platform's equivalent.

Never bake a secret into an image. See [Configuration](./configuration.md).

## Networking

- The container listens on `0.0.0.0:8080`.
- The platform Service routes to the container port.
- TLS usually terminates at the ingress or load balancer. The app sees plain HTTP from a trusted proxy.
- If the app builds absolute URLs or enforces CORS, configure the public origin and handle forwarded headers consistently at the proxy.

## A minimal Kubernetes Deployment

```yaml title="k8s/deployment.yaml"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: articles-api
spec:
  replicas: 2
  selector:
    matchLabels:
      app: articles-api
  template:
    metadata:
      labels:
        app: articles-api
    spec:
      terminationGracePeriodSeconds: 30
      containers:
        - name: api
          image: registry.example.com/articles-api:1.0.0
          ports:
            - containerPort: 8080
          args:
            - --jetleaf.profiles.active=prod
            - --server.host=0.0.0.0
          envFrom:
            - secretRef:
                name: articles-api-secrets
          readinessProbe:
            httpGet:
              path: /health/ready
              port: 8080
          livenessProbe:
            httpGet:
              path: /health/live
              port: 8080
```

The probes call controllers you write. Jetleaf does not expose actuator HTTP endpoints.

## Jobs and migrations

Run schema migrations as a separate job before the new Deployment rolls out:

- Build a migration entry point (`bin/migrate.dart`) into its own image or the same image with a different command.
- Run it as a Job with a single completion.
- Only after it succeeds, roll the service.

A scheduled worker is a CronJob running the same image with a different entry point.

## Graceful shutdown

Kubernetes sends `SIGTERM` and waits `terminationGracePeriodSeconds` before `SIGKILL`. Jetleaf drains requests and runs `@PreDestroy` hooks. Keep cleanup short and make sure the grace period is longer than the slowest request you allow.

Readiness matters here: when a pod starts shutting down, remove it from the Service before killing it, or requests will be routed to a dying process.

## Logs

Write structured logs to stdout and let the platform collect them. Do not write to files inside an ephemeral container unless the platform mounts a volume. See [Logging](../core-concepts/logging.md).

## Scaling

- Scale stateless services horizontally.
- Schedule work on one replica, or take a lock. Every replica runs its own scheduler.
- Watch connection counts: each replica opens its own pool.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Pods restart in a loop | Startup fails, often a missing env var | Read the logs |
| Readiness never passes | The probe path or port is wrong | Check the controller and the port |
| Requests hit a terminating pod | No readiness drain | Use preStop sleep or a proper readiness check |
| Requests time out under load | Pool or replica count too small | Scale or raise the pool |
| The job never finishes | A client keeps the process alive | Close the context |
| Migrations ran twice | Two replicas ran the job | One job, one runner |
| Secrets appear in the image | Build args | Runtime environment |
| Logs are missing | Writing to a file in an ephemeral filesystem | Log to stdout |

For the image itself see [Containers](./containers.md).
