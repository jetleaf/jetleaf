# `jetleaf_batch`: Architectural Specification & Implementation Roadmap

> **Chunk-Oriented Batch Processing, Job Orchestration and Restartability for Dart**  
> Status: Proposed Production Specification  
> Package: `packages/jetleaf_batch`  
> Author: Jetleaf Engineering  
> Architectural Benchmark: Spring Batch

---

## 1. Executive Summary & Core Philosophy

### 1.1 The Objective

`jetleaf_batch` is the canonical batch-processing framework for the Jetleaf ecosystem. It provides Dart developers with an enterprise-grade job engine equivalent to **Spring Batch**:

- **Declarative Jobs and Steps**: `@Job`, `@Step`, `@Tasklet` and chunk-oriented steps composed through annotations and typed APIs.
- **Chunk Processing**: `ItemReader → ItemProcessor → ItemWriter` with configurable commit intervals and a transaction per chunk.
- **Durable Execution State**: a `JobRepository` that records job instances, executions, step executions, parameters and serialized execution contexts.
- **Restartability**: a failed job resumes from its last committed chunk instead of reprocessing everything.
- **Fault Tolerance**: skip, retry and rollback policies per exception type, with limits and listeners.
- **Partitioning and Scaling**: local partitioning across isolates (with `jetleaf_reactor`) and remote partitioning through `jetleaf_messaging`.
- **Operational Control**: start, stop, restart and abandon through `JobOperator`, the CLI and an actuator endpoint.
- **Enterprise Extensibility**: every reader, writer, listener, repository and partition handler is replaceable through Jetleaf Pods.

Batch is a first-class Jetleaf application type: it runs as a CLI (`ApplicationType.NONE` + `CommandLineRunner`), as a scheduled task inside a server, or as a worker in a distributed cluster.

### 1.2 Separation of Concerns & DRY Principles

```
┌────────────────────────────────────────────────────────────────────────┐
│                       LAUNCH & OPERATIONS LAYER                        │
│   CLI │ @Scheduled │ Actuator endpoint │ JobOperator (start/stop/...)  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                        JOB ORCHESTRATION LAYER                         │
│   JobLauncher │ JobDefinition │ JobExecution │ Flow / transitions      │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                        STEP EXECUTION LAYER                            │
│   ChunkStep │ TaskletStep │ PartitionStep │ Listeners │ Skip/Retry     │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                     ITEM PROCESSING LAYER                              │
│   ItemReader<T> │ ItemProcessor<I,O> │ ItemWriter<T> │ ExecutionContext│
└───────────────────────────────────┬────────────────────────────────────┘
                                    │
                                    ▼
┌────────────────────────────────────────────────────────────────────────┐
│                   PERSISTENCE & INTEGRATION LAYER                      │
│  JobRepository (jetleaf_data) │ Transactions │ Actuator │ Messaging    │
└────────────────────────────────────────────────────────────────────────┘
```

The layering mirrors Jetleaf's own conventions: `jetleaf_batch` depends on `jetleaf_core`, `jetleaf_data`, `jetleaf_scheduling` and `jetleaf_actuator`. Remote partitioning optionally depends on `jetleaf_messaging`. Local partitioning optionally depends on `jetleaf_reactor`. The batch engine never duplicates repository or transaction logic that `jetleaf_data` already owns.

### 1.3 What Already Exists

- `packages/jetleaf_data`: entities, repositories, dialects and declarative transactions, including `ZoneTransactionHolder`.
- `packages/jetleaf_scheduling`: task scheduler, triggers and scheduled task metadata, useful for launching recurring jobs.
- `packages/jetleaf_actuator`: monitoring and health infrastructure for job metrics and an admin endpoint.
- `packages/jetleaf_validation`: validation of job parameters and configuration.
- `packages/jetson`: JSON/model mapping for execution-context serialization.
- `libraries/jetleaf_core`: Pods, lifecycle, environment and `CommandLineRunner` for CLI execution.
- `libraries/jetleaf_tools`: AOT scanning for batch annotations.
- `jetleaf_reactor` (planned): isolate scheduling for parallel and partitioned steps.
- `jetleaf_messaging` (planned): remote partitioning and job coordination.

### 1.4 Non-Goals

- A general workflow engine. Long-running business workflows with compensation belong to `jetleaf_saga`.
- A stream-processing engine. Continuous processing with windows and state belongs to the messaging layer.
- A scheduler. `jetleaf_scheduling` owns cron and fixed-rate triggering; batch owns what happens after a launch.
- An ETL UI. v1 ships an actuator endpoint; a web console is a separate product.
- Distributed transactions. Each chunk is a local transaction; cross-step consistency is handled by restart semantics.

---

## 2. Package File Structure (`packages/jetleaf_batch`)

```text
packages/jetleaf_batch/
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
├── LICENSE
├── lib/
│   ├── jetleaf_batch.dart               # Unified root export
│   └── src/
│       ├── annotation/                  # Declarative job and step model
│       │   ├── enable_batch_processing.dart
│       │   ├── job.dart
│       │   ├── step.dart
│       │   ├── chunk.dart
│       │   ├── tasklet.dart
│       │   ├── job_parameter.dart
│       │   ├── scope.dart               # @JobScope, @StepScope
│       │   ├── listeners.dart           # @BeforeJob, @AfterStep, @OnSkipInWrite, ...
│       │   └── partitioner.dart
│       ├── core/                        # Domain model
│       │   ├── batch_status.dart
│       │   ├── exit_status.dart
│       │   ├── job_parameters.dart
│       │   ├── job_instance.dart
│       │   ├── job_execution.dart
│       │   ├── step_execution.dart
│       │   ├── execution_context.dart
│       │   └── exceptions.dart
│       ├── job/                         # Job orchestration
│       │   ├── job_definition.dart
│       │   ├── job_launcher.dart
│       │   ├── simple_job_launcher.dart
│       │   ├── job_explorer.dart
│       │   ├── job_operator.dart
│       │   └── job_listener.dart
│       ├── step/                        # Step execution
│       │   ├── step_definition.dart
│       │   ├── chunk_step_definition.dart
│       │   ├── tasklet_step_definition.dart
│       │   ├── partition_step_definition.dart
│       │   ├── step_listener.dart
│       │   └── step_execution_context.dart
│       ├── item/                        # Item processing contracts
│       │   ├── item_reader.dart
│       │   ├── item_processor.dart
│       │   ├── item_writer.dart
│       │   ├── item_stream.dart
│       │   └── implementations/
│       │       ├── csv_item_reader.dart
│       │       ├── json_item_reader.dart
│       │       ├── json_item_writer.dart
│       │       ├── fixed_width_item_reader.dart
│       │       ├── repository_item_reader.dart
│       │       ├── repository_item_writer.dart
│       │       └── composite_item_writer.dart
│       ├── repository/                  # Durable job state
│       │   ├── job_repository.dart
│       │   ├── in_memory_job_repository.dart
│       │   ├── sql_job_repository.dart
│       │   ├── job_instance_dao.dart
│       │   ├── job_execution_dao.dart
│       │   └── step_execution_dao.dart
│       ├── retry/                       # Skip, retry and rollback
│       │   ├── skip_policy.dart
│       │   ├── retry_policy.dart
│       │   └── exception_classifier.dart
│       ├── partition/                   # Scaling
│       │   ├── partitioner.dart
│       │   ├── partition_handler.dart
│       │   ├── local_partition_handler.dart
│       │   └── remote_partition_handler.dart
│       ├── config/                      # Batch configuration
│       │   └── batch_properties.dart
│       └── support/                     # Actuator and CLI helpers
│           ├── batch_actuator_endpoint.dart
│           ├── batch_health_indicator.dart
│           └── batch_command_line_runner.dart
├── resources/
│   └── schema/
│       ├── postgres.sql
│       ├── mysql.sql
│       └── sqlite.sql
└── test/
    ├── core/
    │   ├── job_execution_test.dart
    │   └── job_parameters_test.dart
    ├── item/
    │   ├── chunk_engine_test.dart
    │   └── csv_reader_test.dart
    ├── repository/
    │   ├── in_memory_job_repository_test.dart
    │   └── sql_job_repository_test.dart
    ├── retry/
    │   └── skip_retry_test.dart
    └── partition/
        └── local_partition_test.dart
```

Register the package in the root `pubspec.yaml` workspace, and update `publishable.md` and `RELEASE_TRACKER.md`.

---

## 3. Domain Modeling Specification

### 3.1 Annotations Definition

```dart
@Target({TargetKind.classType})
final class EnableBatchProcessing extends ReflectableAnnotation {
  const EnableBatchProcessing();
  @override
  Type get annotationType => EnableBatchProcessing;
}

@Target({TargetKind.classType, TargetKind.method})
final class Job extends ReflectableAnnotation {
  final String name;
  final bool restartable;
  const Job(this.name, {this.restartable = true});
  @override
  Type get annotationType => Job;
}

@Target({TargetKind.method})
final class Step extends ReflectableAnnotation {
  final String name;
  final String? next;
  final String? on;
  final bool allowStartIfComplete;
  const Step(this.name, {this.next, this.on, this.allowStartIfComplete = false});
  @override
  Type get annotationType => Step;
}

@Target({TargetKind.method})
final class Chunk extends ReflectableAnnotation {
  final int commitInterval;
  final int? skipLimit;
  final int? retryLimit;
  const Chunk({
    this.commitInterval = 100,
    this.skipLimit,
    this.retryLimit,
  });
  @override
  Type get annotationType => Chunk;
}

@Target({TargetKind.method})
final class Tasklet extends ReflectableAnnotation {
  const Tasklet();
  @override
  Type get annotationType => Tasklet;
}

@Target({TargetKind.parameter})
final class JobParameter extends ReflectableAnnotation {
  final String name;
  final bool identifying;
  const JobParameter(this.name, {this.identifying = true});
  @override
  Type get annotationType => JobParameter;
}

@Target({TargetKind.classType})
final class JobScope extends ReflectableAnnotation {
  const JobScope();
  @override
  Type get annotationType => JobScope;
}

@Target({TargetKind.classType})
final class StepScope extends ReflectableAnnotation {
  const StepScope();
  @override
  Type get annotationType => StepScope;
}

@Target({TargetKind.method})
final class Partitioner extends ReflectableAnnotation {
  /// Number of partitions (supports literal digits or `#{...}` placeholders).
  final String gridSize;
  const Partitioner({this.gridSize = '4'});
  @override
  Type get annotationType => Partitioner;
}
```

Listener annotations (`@BeforeJob`, `@AfterJob`, `@BeforeStep`, `@AfterStep`, `@OnSkipInRead`, `@OnSkipInProcess`, `@OnSkipInWrite`, `@OnRetry`) are method-level markers discovered by `jetleaf_tools`.

### 3.2 Status and Exit Codes

```dart
enum BatchStatus {
  completed,
  starting,
  started,
  stopping,
  stopped,
  failed,
  abandoned,
  unknown,
}

final class ExitStatus {
  static const ExitStatus executing = ExitStatus('EXECUTING');
  static const ExitStatus completed = ExitStatus('COMPLETED');
  static const ExitStatus failed = ExitStatus('FAILED');
  static const ExitStatus stopped = ExitStatus('STOPPED');
  static const ExitStatus noop = ExitStatus('NOOP');

  final String exitCode;
  final String? description;
  const ExitStatus(this.exitCode, [this.description]);

  bool isRunning() => exitCode == 'EXECUTING' || exitCode == 'RUNNING';
  bool isSuccess() => exitCode == 'COMPLETED' || exitCode == 'NOOP';
}
```

### 3.3 Parameters and Execution Context

```dart
final class JobParameterValue {
  final Object? value;
  final bool identifying;
  const JobParameterValue(this.value, {this.identifying = true});

  String asString() => value?.toString() ?? '';
}

final class JobParameters {
  final Map<String, JobParameterValue> _values;
  const JobParameters(this._values);

  factory JobParameters.fromMap(Map<String, Object?> values) =>
      JobParameters(values.map((key, value) => MapEntry(key, JobParameterValue(value))));

  JobParameterValue? operator [](String name) => _values[name];
  Map<String, JobParameterValue> asMap() => Map.unmodifiable(_values);

  /// A stable key built only from identifying parameters.
  String toIdentifyingKey() { /* sorted name=value pairs, hashed */ }
}

final class ExecutionContext {
  final Map<String, Object?> _values;

  /// Creates a mutable execution context seeded with an optional copy of [values].
  /// (Do not default directly to `const {}`, which throws on [put].)
  ExecutionContext([Map<String, Object?>? values])
      : _values = values != null ? Map<String, Object?>.of(values) : <String, Object?>{};

  Object? get(String key) => _values[key];
  void put(String key, Object? value) => _values[key] = value;
  Map<String, Object?> asMap() => Map.unmodifiable(_values);
  String toJson() => jsonEncode(_values);
  static ExecutionContext fromJson(String source) =>
      ExecutionContext(jsonDecode(source) as Map<String, Object?>);
}
```

---

## 4. Job Abstraction Hierarchy

```dart
/// A runnable job definition.
abstract interface class JobDefinition {
  String getName();
  bool isRestartable();
  Future<JobExecution> execute(JobExecution execution);
}

/// A step definition inside a job.
abstract interface class StepDefinition {
  String getName();
  Future<StepExecution> execute(StepExecution execution, JobRepository repository);
}

/// A single attempt to run a job with a set of parameters.
final class JobInstance {
  final int id;
  final String jobName;
  final String jobKey;
  const JobInstance({required this.id, required this.jobName, required this.jobKey});
}

/// One execution of a [JobInstance] (kept free of repository references so it
/// stays a pure, serializable domain object).
final class JobExecution {
  final int id;
  final JobInstance instance;
  final JobParameters parameters;
  BatchStatus status;
  ExitStatus exitStatus;
  DateTime startTime;
  DateTime? endTime;
  ExecutionContext context;
  final List<StepExecution> steps = [];

  JobExecution({
    required this.id,
    required this.instance,
    required this.parameters,
    required this.status,
    required this.exitStatus,
    required this.startTime,
    required this.context,
  });
}

/// One execution of a step inside a [JobExecution].
final class StepExecution {
  final int id;
  final String stepName;
  final JobExecution jobExecution;
  BatchStatus status;
  ExitStatus exitStatus;
  int readCount;
  int writeCount;
  int commitCount;
  int rollbackCount;
  int skipCount;
  ExecutionContext context;

  StepExecution({
    required this.id,
    required this.stepName,
    required this.jobExecution,
    required this.status,
    required this.exitStatus,
    this.readCount = 0,
    this.writeCount = 0,
    this.commitCount = 0,
    this.rollbackCount = 0,
    this.skipCount = 0,
    ExecutionContext? context,
  }) : context = context ?? ExecutionContext();
}

/// Durable state store.
abstract interface class JobRepository {
  Future<JobExecution> createJobExecution(String jobName, JobParameters parameters);
  Future<void> updateJobExecution(JobExecution execution);
  Future<void> updateStepExecution(StepExecution execution);
  Future<JobExecution?> findJobExecution(int id);
  Future<StepExecution?> findStepExecution(int id);
  Future<List<JobExecution>> findExecutions(JobInstance instance);
  Future<JobInstance?> findJobInstance(String jobName, String jobKey);
}

/// Starts jobs.
abstract interface class JobLauncher {
  Future<JobExecution> run(JobDefinition job, JobParameters parameters);
}

/// Read-only inspection.
abstract interface class JobExplorer {
  Future<List<JobInstance>> findJobInstances(String jobName);
  Future<List<JobExecution>> findJobExecutions(JobInstance instance);
  Future<Set<String>> getJobNames();
}

/// Operational control.
abstract interface class JobOperator {
  Future<JobExecution> start(String jobName, JobParameters parameters);
  Future<JobExecution> restart(int executionId);
  Future<void> stop(int executionId);
  Future<void> abandon(int executionId);
  Future<Set<String>> getRunningExecutions();
}
```

`SqlJobRepository` implements `JobRepository` on top of `jetleaf_data`; `InMemoryJobRepository` supports tests and ephemeral jobs.

---

## 5. Chunk Processing Engine

### 5.1 Item Contracts

```dart
sealed class ReadResult<T> {
  const ReadResult();
}

/// A value was read. This permits nullable domain values without using null
/// as an end-of-input sentinel.
final class ReadItem<T> extends ReadResult<T> {
  final T value;
  const ReadItem(this.value);
}

final class EndOfInput<T> extends ReadResult<T> {
  const EndOfInput();
}

abstract interface class ItemReader<T> {
  Future<ReadResult<T>> read();
  Future<void> open(ExecutionContext context);
  Future<void> close();
  Future<void> update(ExecutionContext context);
}

abstract interface class ItemProcessor<I, O> {
  /// Returning null filters the item out of the write batch.
  Future<O?> process(I item);
}

abstract interface class ItemWriter<T> {
  Future<void> write(List<T> items);
}
```

Readers are stateful and streaming: `CsvItemReader` reads line by line, `JsonItemReader` streams JSON array elements, `RepositoryItemReader` pages through a `jetleaf_data` repository, and each stores its position in the execution context so a restart resumes correctly.

### 5.2 Chunk Loop

```dart
final class ChunkStepDefinition<I, O> implements StepDefinition {
  final String _name;
  final ItemReader<I> reader;
  final ItemProcessor<I, O>? processor;
  final ItemWriter<O> writer;
  final int commitInterval;
  final SkipPolicy skipPolicy;
  final BatchRetryPolicy retryPolicy;

  ChunkStepDefinition(
    this._name, {
    required this.reader,
    required this.writer,
    this.processor,
    this.commitInterval = 100,
    this.skipPolicy = SkipPolicy.none,
    this.retryPolicy = BatchRetryPolicy.none,
  });

  @override
  String getName() => _name;

  @override
  Future<StepExecution> execute(StepExecution execution, JobRepository repository) async {
    final buffer = <O>[];

    await reader.open(execution.context);

    try {
      while (true) {
        final result = await reader.read();
        if (result is EndOfInput<I>) break;
        final item = (result as ReadItem<I>).value;
        execution.readCount++;

        final processed = processor == null ? item as O : await processor!.process(item);
        if (processed != null) buffer.add(processed);

        if (buffer.length >= commitInterval) {
          await _writeAndCommit(buffer, execution, repository);
          buffer.clear();
        }
      }

      if (buffer.isNotEmpty) {
        await _writeAndCommit(buffer, execution, repository);
        buffer.clear();
      }

      execution.status = BatchStatus.completed;
      execution.exitStatus = ExitStatus.completed;
    } catch (error, stackTrace) {
      execution.status = BatchStatus.failed;
      execution.exitStatus = ExitStatus.failed;
      rethrow;
    } finally {
      await reader.update(execution.context);
      await reader.close();
      await repository.updateStepExecution(execution);
    }

    return execution;
  }

  Future<void> _writeAndCommit(
    List<O> items,
    StepExecution execution,
    JobRepository repository,
  ) async {
    await writer.write(items);
    execution.writeCount += items.length;
    execution.commitCount++;
    await reader.update(execution.context);
    await repository.updateStepExecution(execution);
  }
}
```

The real implementation wraps `_writeAndCommit` in a transaction using `jetleaf_data`'s `PlatformTransactionManager` (`getTransaction` / `commit` / `rollback`, or a thin `TransactionTemplate` helper added on top of it — `jetleaf_data` does not ship a `TransactionTemplate` today), so the database write and the execution-context update commit atomically. That is the central correctness invariant for **transactional resources**: **if the chunk committed, the context says so; if the context says so, the chunk committed.** The reader cursor is advanced only inside that transaction.

This is deliberately not an exactly-once promise. A crash after an external side effect (an HTTP call, file append, email, or broker publish) and before the transaction commits causes the chunk to be replayed. Such writers must be idempotent, use a stable item key, or record an outbox entry in the same transaction. The framework documents the guarantee as *at-least-once item processing with atomic state checkpointing*.

### 5.3 Skip and Retry

```dart
abstract interface class SkipPolicy {
  static const SkipPolicy none = _NoSkip();

  factory SkipPolicy.limit(
    int limit, {
    List<Type> include = const [],
    List<Type> exclude = const [],
  }) =>
      _LimitedSkipPolicy(limit, include.toSet(), exclude.toSet());

  bool shouldSkip(Object error, int skipCount);
}

/// Named `BatchRetryPolicy` to avoid colliding with `jetleaf_retry`'s
/// `RetryPolicy` contract (an adapter bridges to `jetleaf_retry` where desired).
abstract interface class BatchRetryPolicy {
  static const BatchRetryPolicy none = _NoRetry();

  factory BatchRetryPolicy.limit(
    int limit, {
    List<Type> include = const [],
    List<Type> exclude = const [],
  }) =>
      _LimitedRetryPolicy(limit, include.toSet(), exclude.toSet());

  bool canRetry(Object error, int retryCount);
  Duration backoff(int retryCount);
}
```

Semantics:

- The chunk loop retains the current chunk's raw input items (`List<I>`) in memory until the transaction commits (since `ItemReader` is forward-only and has no `seek`/`reset` method).
- On a chunk failure, retry processing/writing the buffered chunk up to `retryLimit` with backoff.
- When retries are exhausted, apply the skip policy item by item across the buffered chunk: skipped items are counted and the remaining items are written.
- Skips are capped; exceeding the cap fails the step.
- `rollbackFor`/`noRollbackFor` classify exceptions exactly as `jetleaf_data` does.
- Listeners observe skip, retry and rollback events.

---

## 6. Job Repository & Persistence

### 6.1 Schema

```sql
CREATE TABLE BATCH_JOB_INSTANCE (
  JOB_INSTANCE_ID BIGINT PRIMARY KEY,
  VERSION         BIGINT,
  JOB_NAME        VARCHAR(100) NOT NULL,
  JOB_KEY         VARCHAR(32) NOT NULL,
  UNIQUE (JOB_NAME, JOB_KEY)
);

CREATE TABLE BATCH_JOB_EXECUTION (
  JOB_EXECUTION_ID BIGINT PRIMARY KEY,
  VERSION          BIGINT,
  JOB_INSTANCE_ID  BIGINT NOT NULL,
  CREATE_TIME      TIMESTAMP NOT NULL,
  START_TIME       TIMESTAMP,
  END_TIME         TIMESTAMP,
  STATUS           VARCHAR(10),
  EXIT_CODE        VARCHAR(20),
  EXIT_MESSAGE     VARCHAR(2500),
  LAST_UPDATED     TIMESTAMP,
  CONSTRAINT FK_JOB_EXECUTION_INSTANCE
    FOREIGN KEY (JOB_INSTANCE_ID) REFERENCES BATCH_JOB_INSTANCE (JOB_INSTANCE_ID)
);

CREATE TABLE BATCH_JOB_EXECUTION_PARAMS (
  JOB_EXECUTION_ID BIGINT NOT NULL,
  PARAMETER_NAME   VARCHAR(100) NOT NULL,
  PARAMETER_VALUE  VARCHAR(2500),
  IDENTIFYING      BOOLEAN NOT NULL,
  PRIMARY KEY (JOB_EXECUTION_ID, PARAMETER_NAME)
);

CREATE TABLE BATCH_STEP_EXECUTION (
  STEP_EXECUTION_ID BIGINT PRIMARY KEY,
  VERSION           BIGINT,
  STEP_NAME         VARCHAR(100) NOT NULL,
  JOB_EXECUTION_ID  BIGINT NOT NULL,
  START_TIME        TIMESTAMP,
  END_TIME          TIMESTAMP,
  STATUS            VARCHAR(10),
  COMMIT_COUNT      INT,
  READ_COUNT        INT,
  FILTER_COUNT      INT,
  WRITE_COUNT       INT,
  EXIT_CODE         VARCHAR(20),
  EXIT_MESSAGE      VARCHAR(2500),
  CONSTRAINT FK_STEP_EXECUTION_JOB FOREIGN KEY (JOB_EXECUTION_ID)
    REFERENCES BATCH_JOB_EXECUTION (JOB_EXECUTION_ID)
);

CREATE TABLE BATCH_JOB_EXECUTION_CONTEXT (
  JOB_EXECUTION_ID BIGINT PRIMARY KEY,
  SHORT_CONTEXT    VARCHAR(2500),
  SERIALIZED_CONTEXT TEXT
);

CREATE TABLE BATCH_STEP_EXECUTION_CONTEXT (
  STEP_EXECUTION_ID BIGINT PRIMARY KEY,
  SHORT_CONTEXT     VARCHAR(2500),
  SERIALIZED_CONTEXT TEXT
);
```

Sequences (or identity columns) are dialect-specific and generated by `jetleaf_data`'s schema tools. Execution contexts are serialized with `jetson` into JSON in v1; a binary serializer can be added later behind the same `ExecutionContextSerializer` contract.

### 6.2 Restart Semantics

- A `JobInstance` is identified by job name plus the identifying parameter key.
- A completed instance cannot run again with the same parameters; changing a non-identifying parameter creates a new execution of the same instance, while changing an identifying one creates a new instance.
- `restart(executionId)` finds the last failed or stopped execution, copies its context, and resumes each step from its persisted context.
- Steps that already completed are skipped unless `allowStartIfComplete` is set.
- Restart is refused for `ABANDONED` executions and for successful ones.
- The reader stores its offset/cursor; writers are expected to be idempotent. A chunk boundary is an atomic checkpoint for transactional resources, not an exactly-once boundary for external side effects.

### 6.3 Transaction Boundary

`jetleaf_data`'s `ZoneTransactionHolder` binds the active transaction to the current zone. The chunk loop runs each commit inside a zone-scoped transaction:

1. Open a transaction for the chunk.
2. Write the items.
3. Update the step execution context.
4. Commit.
5. Only after commit, advance the in-memory cursor.

If the process dies before commit, both the data and the context roll back; the chunk is reprocessed on restart. If it dies after commit but before the next read, the context points past the committed chunk. This is why the context update must share the transaction.

---

## 7. Partitioning and Scaling

```dart
abstract interface class Partitioner {
  /// Splits [gridSize] partitions, typically keyed by range or bucket.
  Future<Map<String, ExecutionContext>> partition(int gridSize);
}

abstract interface class PartitionHandler {
  Future<StepExecution> handle(StepExecution managerExecution, List<StepExecution> partitions);
}

/// Runs partitions as isolate tasks when jetleaf_reactor is available.
final class LocalPartitionHandler implements PartitionHandler { /* ... */ }

/// Dispatches partitions as messages when jetleaf_messaging is available.
final class RemotePartitionHandler implements PartitionHandler { /* ... */ }
```

- **Local partitioning**: each partition is an independent step execution on an isolate. Execution contexts are isolated; the aggregate counts are merged into the manager step. Database connections are per worker.
- **Remote partitioning**: the manager sends a `StepExecutionRequest` (step name, execution context, job parameters) to a worker queue; workers execute the step and reply with a `StepExecutionResponse`. Requires the messaging package and is therefore a later phase.
- **Concurrency limit**: `gridSize` is bounded by the worker count and connection pool size; unbounded partitioning is a footgun.
- **Restart**: partition contexts are persisted like any step context, so only failed partitions are retried.

---

## 8. Launching, Operations and Extensibility

### 8.1 Launch Paths

- **CLI**: `bin/batch.dart` with `ApplicationType.NONE` and `BatchCommandLineRunner`, parsing `--job=import-users --settlementDate=2026-12-18`.
- **Scheduler**: `@Scheduled` from `jetleaf_scheduling` launches a job with generated parameters; overlapping executions are prevented by a job instance check.
- **HTTP**: `POST /actuator/batch/jobs/{name}/start` (secured), with parameters as JSON.
- **Programmatic**: `JobLauncher.run(definition, parameters)`.

### 8.2 Actuator Endpoint

| Endpoint | Purpose |
|---|---|
| `GET /actuator/batch` | Running executions and summary counts |
| `GET /actuator/batch/jobs` | Known job names |
| `GET /actuator/batch/executions/{id}` | Execution detail with steps and counts |
| `POST /actuator/batch/jobs/{name}/start` | Start a job |
| `POST /actuator/batch/executions/{id}/stop` | Stop a running execution |
| `POST /actuator/batch/executions/{id}/restart` | Restart a failed/stopped execution |

Metrics: `batch.job.duration`, `batch.step.read`, `batch.step.write`, `batch.step.skip`, `batch.step.rollback`, `batch.job.failed` (counter), `batch.job.running` (gauge). A health indicator reports `DOWN` when a job has been stuck in `STARTED` beyond a threshold.

### 8.3 Extensibility

Every extension point is a Pod, following the pattern established by `jetleaf_data`:

```dart
@Configuration()
final class CustomBatchConfig {
  @Pod()
  JobRepository auditJobRepository(DatabaseClient client, EntityMetadata metadata) =>
      AuditingJobRepository(SqlJobRepository(client, metadata));

  @Pod()
  ItemWriter<AuditRecord> auditWriter(AuditRepository repository) =>
      RepositoryItemWriter<AuditRecord>(repository);

  @Pod()
  PartitionHandler customPartitionHandler() => ShardedPartitionHandler();
}
```

Conditional defaults (`@ConditionalOnMissingPod`) let users override the repository, launcher, partition handler or any reader/writer without editing the framework.

---

## 9. Verification & Testing Strategy

1. **Domain Tests**: Job parameters, identifying keys, status transitions and execution-context serialization round-trips.
2. **Chunk Engine Tests**: read/process/write counts, commit intervals, filtering by a null processor result, reader exhaustion, and context updates after each commit.
3. **Skip/Retry Tests**: exception classification, skip limits, retry exhaustion, rollback on commit failure, and listeners firing in order.
4. **Repository Tests**: the same suite runs against `InMemoryJobRepository` and `SqlJobRepository` on SQLite, PostgreSQL and MySQL; optimistic locking and context persistence are asserted.
5. **Restart Tests**: fail after N chunks, restart, and assert that the reader resumes from the last committed cursor, counts aggregate correctly, and replayed items are safe with an idempotent writer.
6. **Transaction Boundary Tests**: simulate crashes before and after commit. Verify that uncommitted work is replayed, committed work is not lost, and an idempotent database writer/outbox prevents duplicate externally visible effects.
7. **Partition Tests**: partition contexts are disjoint, aggregate counts are correct, a failed partition is retried, and concurrency is bounded.
8. **Reader/Writer Tests**: CSV/JSON/fixed-width round-trips, malformed rows, encoding, and repository paging.
9. **CLI/Actuator Tests**: start, stop, restart and abandon through the runner and the endpoints; unauthorized access is rejected.
10. **Concurrency Tests**: two launches of the same job instance are rejected; multiple distinct jobs run concurrently within limits.
11. **Performance Tests**: process 1M rows with bounded memory, measure rows/second, and compare chunk sizes; the results and methodology are committed.

---

## Appendix A: Delivery Phases

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 0 | Design record + fixture project | Naming, scopes and repository strategy approved |
| 1 | Domain model, in-memory repository, launcher | Job/step execution statuses and counts persist in memory |
| 2 | Chunk engine + CSV/JSON readers/writers | Chunk counts, filtering and commit intervals proven |
| 3 | SQL job repository + restart | Restart after failure resumes without duplicates on SQLite/Postgres |
| 4 | Skip/retry/listeners | Fault-tolerance suite green |
| 5 | Repository reader/writer via `jetleaf_data` | DB-to-DB job with transactions |
| 6 | Local partitioning (with `jetleaf_reactor`) | Bounded parallel partitions with aggregate counts |
| 7 | CLI, scheduler launch, actuator endpoint | Start/stop/restart through all three paths |
| 8 | Remote partitioning (with `jetleaf_messaging`) | Manager/worker partitions over a broker |
| 9 | Hardening, docs, benchmarks, release | Definition of done met |

## Appendix B: Risk Register

| Risk | Impact | Mitigation |
|---|---|---|
| Pod scope gap (`@JobScope`/`@StepScope`) | Late-bound parameters cannot be injected | Extend the pod scope system in `jetleaf_core`, or emulate with a batch scope registry; decide in Phase 0 |
| Restart correctness | Duplicate or lost processing | Context update inside the chunk transaction; crash tests |
| Long-running jobs block an isolate | Server latency | Run batch in a dedicated isolate/process or `ApplicationType.NONE` |
| Reader state not persisted | Restart reprocesses everything | Persist cursors in the execution context; test every reader |
| Partitioned workers duplicate connections | Resource exhaustion | Bound grid size by pool size; per-worker pools |
| Remote partitioning depends on messaging | Schedule slip | Local partitioning first; remote behind an optional dependency |
| Execution-context serialization drift | Restart cannot deserialize old contexts | Versioned JSON envelope; migration tests |
| Schema differences across dialects | Repository failures | Generate DDL through `jetleaf_data`; test all supported dialects |
| Job parameters as a security surface | Injection or unauthorized runs | Validate parameters; secure actuator endpoints; allow-list types |
| Hot reload during a running job | Corrupted state | Jobs run in a non-reloadable isolate or are drained before reload |
| Concurrent instances of the same job | Double processing | Unique instance key + start guard |

## Appendix C: Open Decisions

| Decision | Options | Recommendation |
|---|---|---|
| Package location | `packages/jetleaf_batch` vs `libraries/` | `packages/jetleaf_batch` |
| Annotation naming | `@Job`/`@Step` vs `@BatchJob`/`@BatchStep` | `@Job`/`@Step` with runtime types `JobDefinition`/`StepDefinition` |
| Job repository | `jetleaf_data` entities vs raw SQL | Entities + repositories for portability; raw SQL only in migrations |
| Scope implementation | Extend pod scopes vs batch registry | Batch registry first; propose a core scope API if it generalizes |
| Initial repository | In-memory vs SQL | In-memory for the engine, SQL in Phase 3 |
| Context format | JSON vs binary | JSON via `jetson` in v1, versioned envelope |
| Partitioning | Local vs remote first | Local first |
| Admin surface | Actuator only vs web console | Actuator only in v1 |
| Restart policy | Automatic vs operator-triggered | Operator-triggered |
