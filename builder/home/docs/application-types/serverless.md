---
title: Serverless functions
description: "Running Jetleaf as a short-lived function: the per-invocation lifecycle, the adapter boundary, cold starts, configuration, error signaling and testing."
---

# Serverless functions

A serverless function is a short-lived process invoked per event. The platform starts, stops and scales it. You own the handler and the Jetleaf context around it.

This is an application shape, not a separate framework. Everything you know about pods, configuration and lifecycle still applies, with a much shorter lifetime.

## The per-invocation lifecycle

1. The platform starts or reuses an instance.
2. The adapter parses the event and calls your entry point.
3. Jetleaf creates the context and resolves the pods the handler needs.
4. Your handler runs.
5. The context closes, releasing pools, files and clients.
6. The platform records success or failure.

Steps 3 and 5 are yours to get right. A function that creates a context and never closes it leaks resources across warm invocations.

## The adapter boundary

Jetleaf does not ship a FaaS adapter. The platform's runtime or a Dart package provides it, and it knows the event format, the response format and the deployment packaging.

Keep the adapter at the edge:

```dart title="bin/handler.dart"
Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(HandlerApplication(), args);
  if (context == null) return;

  try {
    final handler = await context.getPod<EventHandler>('eventHandler');
    await handler.handle(args);
  } finally {
    await context.close();
  }
}
```

The handler is an ordinary pod. The adapter calls `main`; Jetleaf builds the application around it.

## Application type

Most functions use `ApplicationType.NONE`, because the platform owns the HTTP surface. An HTTP function that receives a full request may still use the web layer, in which case the web type is detected. Decide from the event shape, not from the word "serverless".

## Cold starts

A cold start is the first invocation on a new instance. Jetleaf's AOT build avoids runtime scanning, which removes one source of startup cost. The rest is up to the application:

- Keep the pod graph small for the function.
- Avoid opening database pools you do not use.
- Do not start schedulers or background loops.
- Load large assets lazily, not in `@PostConstruct`.

## Configuration

Use environment variables and profiles like any other app. A function usually has a small set of keys: a database URL, an API key, a queue name. Validate them at startup so a missing key fails the invocation with a clear message.

## Signaling errors

The platform needs to know that an invocation failed. Throwing an exception is the usual signal. If the adapter reads an exit code, return a non-zero one. Returning a normal value means success.

Do not swallow exceptions inside the handler just to keep the function "green". The platform's retry and dead-letter behavior depends on the failure.

## State

Assume the instance can be discarded. Warm instances may be reused, but memory is not durable storage. Put state in a database, a queue or an object store.

## Testing

Call the handler with a sample event in a test. Assert the result and assert that the context closed. Then run the adapter locally if the platform provides an emulator.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Invocations pile up | The context is never closed | Close it in a `finally` |
| Cold starts are slow | A large pod graph or eager I/O | Slim the graph, lazy-load |
| Configuration is missing | No environment keys | Validate at startup |
| Retries never happen | The handler swallows exceptions | Let failures propagate |
| Data disappears | State kept in memory | Move it to a durable store |
| The function times out | A scheduler or long-lived client | Remove background work |
| It works locally, fails deployed | The adapter or permissions differ | Test with the platform's emulator |

For the general non-web shape see [CLI applications](../cli/overview.md), and for the marketing overview see [/serverless](/serverless).
