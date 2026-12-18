import type { Guide } from './guide-types';

export const guidesTwo: Guide[] = [
  {
    slug: 'transactions',
    title: 'Transactions in depth',
    desc: 'Transactional boundaries, propagation, rollback rules, read-only work and the self-invocation trap.',
    tags: ['Data'],
    time: '30m',
    level: 'Intermediate',
    sections: [
      {
        id: 'boundary',
        title: 'Put the boundary around the use case',
        body: [
          'A repository call is one statement. A use case that reads, decides and writes needs one transaction around all of it.',
          'The defaults are `propagation: required`, `isolation: readCommitted`, `timeoutSeconds: 30`, `readOnly: false`, `rollbackFor: [Exception, Error]` and an empty `noRollbackFor`.',
        ],
        code: {
          filename: 'lib/order_service.dart',
          code: `import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Service()
class OrderService {
  final OrderRepository _orders;

  OrderService(this._orders);

  @Transactional(timeoutSeconds: 10)
  Future<Order> pay(String id) async {
    final order = await _orders.findById(id);
    if (order == null) throw NotFoundException(id);

    order.markPaid();
    return _orders.save(order);
  }
}`,
        },
      },
      {
        id: 'propagation',
        title: 'Propagation',
        body: [
          'Propagation decides what happens when an already transactional call reaches another transactional method. `required` joins the existing transaction or starts one. `requiresNew` always starts a new one, which is useful for audit records that must survive a rollback.',
          'Do not guess the enum names. Check the `Propagation` values in the data reference before relying on a specific one.',
        ],
      },
      {
        id: 'rollback',
        title: 'Rollback rules',
        body: [
          'Exceptions and Errors roll back by default. If a failure should still commit, add it to `noRollbackFor`, and be sure that is what you want.',
          'A thrown domain exception rolls back and then travels to the exception advice, which chooses the response.',
        ],
      },
      {
        id: 'self',
        title: 'The self-invocation trap',
        body: [
          'Interception happens through a generated proxy. Calling an annotated method from another method of the same object bypasses the proxy, and the transaction never starts.',
          'Split the method into another pod, or call the proxy through the container.',
        ],
        note:
          'If a transaction seems to do nothing, first check that the call crossed an object boundary.',
      },
      {
        id: 'readonly',
        title: 'Read-only work',
        body: [
          'Mark multi-query reads as `readOnly: true`. It documents intent and lets the driver skip write bookkeeping where supported.',
        ],
      },
    ],
    seeAlso: [{ label: 'Data', to: '/data' }],
  },
  {
    slug: 'background-jobs',
    title: 'Background jobs that survive production',
    desc: 'Schedule work, retry transient failures, avoid overlap and run safely with more than one instance.',
    tags: ['Scheduling', 'Resilience'],
    time: '30m',
    level: 'Intermediate',
    sections: [
      {
        id: 'enable',
        title: 'Enable scheduling',
        body: [
          'Scheduling starts with `@EnableScheduling()` on the application class. It works in a web service or a CLI worker.',
        ],
        code: {
          filename: 'lib/app.dart',
          code: `import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';

@EnableScheduling()
@JetleafApplicationStarter()
class App {}`,
        },
      },
      {
        id: 'job',
        title: 'Write the job',
        body: [
          'Keep the scheduled method thin. It should delegate to a service that can also be called from a controller or a test.',
        ],
        code: {
          filename: 'lib/cleanup_job.dart',
          code: `@Service()
class CleanupJob {
  final CleanupService _cleanup;

  CleanupJob(this._cleanup);

  @Scheduled(cron: '0 0 2 * * *', zone: 'UTC')
  Future<void> purgeExpired() => _cleanup.purgeExpired();
}`,
        },
      },
      {
        id: 'retry',
        title: 'Retry the transient part',
        body: [
          'Put `@Retryable` on the service method, with a bounded attempt count and backoff. List the transient exception types explicitly.',
        ],
        code: {
          filename: 'lib/cleanup_service.dart',
          code: `@Retryable(
  maxAttempts: 3,
  backoff: Backoff(delay: 500, multiplier: 2.0),
  retryFor: [TimeoutException, SocketException],
)
Future<void> purgeExpired() async {
  await _repository.deleteOlderThan(cutoff());
}`,
        },
      },
      {
        id: 'overlap',
        title: 'Overlap and multiple instances',
        body: [
          'fixedRate does not wait for the previous run. If a run can outlast the interval, use fixedDelay or a lock.',
          'Every replica schedules its own copy unless you coordinate. Run the scheduler on one instance or take a database lock before the job.',
        ],
      },
      {
        id: 'test',
        title: 'Test it',
        body: [
          'Call the service method directly in a test. For the schedule itself, test the cron expression or trigger calculation rather than waiting for 2am.',
        ],
      },
    ],
    seeAlso: [
      { label: 'Scheduling tasks', to: '/guides/guide/scheduling-tasks' },
      { label: 'Retry', to: '/docs/ecosystem/retry' },
    ],
  },
  {
    slug: 'method-security',
    title: 'Method security',
    desc: 'Protect service methods with @PreAuthorize, @PostAuthorize, @Secured and @RolesAllowed.',
    tags: ['Security'],
    time: '25m',
    level: 'Intermediate',
    sections: [
      {
        id: 'enable',
        title: 'Enable it',
        body: [
          'Method security is off until `@EnableMethodSecurity()` is present. It needs generated proxies, so run `jl build` after changing annotations.',
        ],
        code: {
          filename: 'lib/app.dart',
          code: `import 'package:jetleaf_security/annotation.dart';

@EnableWebSecurity()
@EnableMethodSecurity()
@JetleafApplicationStarter()
class App {}`,
        },
      },
      {
        id: 'pre',
        title: 'Before the method',
        body: [
          '`@PreAuthorize` runs before the method. A false expression throws `AccessDeniedException`, which the web layer turns into a 403.',
        ],
        code: {
          filename: 'lib/report_service.dart',
          code: `@PreAuthorize("hasRole('ADMIN')")
Future<Report> generate() async {
  return _reports.build();
}`,
        },
      },
      {
        id: 'post',
        title: 'After the method',
        body: [
          '`@PostAuthorize` can inspect the returned object. Use it when access depends on the result, such as an order that belongs to the current user.',
        ],
      },
      {
        id: 'alternatives',
        title: 'Alternatives',
        body: [
          "`@Secured(['ROLE_ADMIN'])` and `@RolesAllowed(['ADMIN'])` do the same job with different syntax. Enable their styles if you use them.",
        ],
      },
      {
        id: 'test',
        title: 'Test the denial path',
        body: [
          'A method-security test that only checks the happy path proves little. Assert the 401 without a token and the 403 with the wrong role.',
        ],
      },
    ],
    seeAlso: [
      { label: 'Authentication', to: '/docs/guides/authentication' },
      { label: 'Security reference', to: '/docs/ecosystem/security' },
    ],
  },
  {
    slug: 'validation',
    title: 'Validation',
    desc: 'Constraint annotations, @Validated request bodies, groups and a custom validator.',
    tags: ['Ecosystem'],
    time: '25m',
    level: 'Intermediate',
    sections: [
      {
        id: 'constraints',
        title: 'Constrain the payload',
        body: [
          'Put constraints on the fields of the request object. Jetleaf validates the object when the parameter is marked `@Validated()`.',
          'Common constraints include `@NotNull`, `@NotEmpty`, `@NotBlank`, `@Email`, `@Size`, `@Min`, `@Max`, `@Pattern`, `@InFuture` and `@InPast`.',
        ],
        code: {
          filename: 'lib/create_article.dart',
          code: `class CreateArticle {
  @NotBlank()
  @Size(min: 3, max: 200)
  final String title;

  @Email()
  final String authorEmail;

  const CreateArticle({required this.title, required this.authorEmail});
}`,
        },
      },
      {
        id: 'binding',
        title: 'Validate at the boundary',
        body: [
          'Validation belongs on the controller parameter, before the work starts. A violation throws `ConstraintViolationException`.',
        ],
        code: {
          filename: 'lib/article_controller.dart',
          code: `@PostMapping(path: '/')
Future<Article> create(
  @RequestBody() @Validated() CreateArticle draft,
) => _articles.create(draft);`,
        },
      },
      {
        id: 'groups',
        title: 'Groups',
        body: [
          'Groups let one class serve create and update with different rules. Mark constraints with a group and validate that group at the call site.',
        ],
      },
      {
        id: 'custom',
        title: 'A custom constraint',
        body: [
          'Extend `WhenValidating`, add `@Constraint([...])` and implement `ConstraintValidator<A, T>`.',
          '`isValid(T? value, A annotation, ValidationContext context)` returns whether the value is acceptable.',
        ],
        code: {
          filename: 'lib/slug.dart',
          code: `@Constraint([SlugValidator()])
class Slug extends WhenValidating {
  const Slug();
}

class SlugValidator implements ConstraintValidator<Slug, String> {
  @override
  bool isValid(String? value, Slug annotation, ValidationContext context) {
    return value != null && RegExp(r'^[a-z0-9-]+$').hasMatch(value);
  }
}`,
        },
      },
      {
        id: 'errors',
        title: 'Shape the error response',
        body: [
          'Handle `ConstraintViolationException` in `@RestControllerAdvice`. The `report` property exposes violations, and `getViolationsForProperty` narrows them to one field.',
        ],
      },
    ],
    seeAlso: [{ label: 'Validation reference', to: '/docs/ecosystem/validation' }],
  },
  {
    slug: 'event-driven',
    title: 'Event-driven in one process',
    desc: 'Define, publish and listen to application events, order listeners, and know when a broker is needed.',
    tags: ['Events'],
    time: '20m',
    level: 'Intermediate',
    sections: [
      {
        id: 'define',
        title: 'Define and publish',
        body: [
          'An event extends `ApplicationEvent` and carries its source and a timestamp. Publish it through the `ApplicationEventBus` or the application context.',
        ],
        code: {
          filename: 'lib/order_events.dart',
          code: `class OrderPlacedEvent extends ApplicationEvent {
  final String orderId;

  OrderPlacedEvent(this.orderId) : super(orderId);
}

// publish
_events.publishEvent(OrderPlacedEvent(order.id));`,
        },
      },
      {
        id: 'listen',
        title: 'Listen',
        body: [
          'The listener parameter type decides what it receives. `EventType<T>()` makes the target explicit. `@Order(n)` sequences multiple listeners, lower values first.',
        ],
        code: {
          filename: 'lib/order_projection.dart',
          code: `@EventListener()
void onOrderPlaced(OrderPlacedEvent event) {
  print('Order \${event.orderId} placed');
}`,
        },
      },
      {
        id: 'broker',
        title: 'When a broker is needed',
        body: [
          'The in-process bus delivers inside one application run. If an event must survive a restart or reach another service, use a broker client and treat Jetleaf events as the local wiring.',
        ],
      },
    ],
    seeAlso: [
      { label: 'Events reference', to: '/docs/core-concepts/events' },
      { label: 'Event-driven page', to: '/event-driven' },
    ],
  },
  {
    slug: 'proxy-generation',
    title: 'How proxy generation works',
    desc: 'See a real proxied service and its generated $$JLInterfaced$$ wrapper, which annotations need one, and how to inspect them.',
    tags: ['Tooling', 'AOT'],
    time: '30m',
    level: 'Advanced',
    sections: [
      {
        id: 'what',
        title: 'What a proxy is',
        body: [
          'A proxy is a generated wrapper around a pod. The container hands out the wrapper, and the wrapper runs advice before or after the real method.',
          'This is how method annotations work without reflection. The generated class calls your method directly and the interception pipeline decides what wraps it.',
        ],
      },
      {
        id: 'sample',
        title: 'A proxied class',
        body: [
          'A normal Jetleaf service. The only requirement is that it is a stereotype-annotated pod with an interceptable method.',
        ],
        code: {
          filename: 'lib/service/audit_service.dart',
          code: `@Service()
class AuditService {
  final Pool<void> _pool;

  const AuditService(this._pool);

  Future<int> record(AuditRequest request) async {
    return _pool.runTx((session) async {
      // insert and return the generated id
    });
  }
}`,
        },
      },
      {
        id: 'generated',
        title: 'The generated proxy',
        body: [
          'The generator writes a class that implements the service, holds a delegate and routes interceptable calls through Interceptable.when. Only methods returning Future or void are intercepted; other members are forwarded.',
          'ClassGettable exposes the runtime type metadata that the pipeline uses in diagnostics.',
        ],
        code: {
          filename: 'lib/_jetleaf/proxies/service/audit_service_audit_service.proxy.dart',
          code: `final class \$\$JLInterfaced\$\$AuditService
    with Interceptable
    implements AuditService, ClassGettable<AuditService> {
  final AuditService delegate;

  late final Class<AuditService> _class = Class.fromQualifiedName(
    'package:my_app/service/audit_service.dart.AuditService',
  );

  \$\$JLInterfaced\$\$AuditService(this.delegate);

  static Class<AuditService> getRealClass() => Class.fromQualifiedName(
        'package:my_app/service/audit_service.dart.AuditService',
      );

  @override
  Future<int> record(AuditRequest request) async {
    return when<int>(
      () async => delegate.record(request),
      delegate,
      'record',
      ExecutableArgument.optional(positional: [request]),
      _class,
    );
  }

  @override
  Class<AuditService> toClass() => _class;
}`,
        },
      },
      {
        id: 'which',
        title: 'Which annotations need one',
        body: ['If behavior is added around a method call, a proxy is involved.'],
        table: {
          head: ['Annotation', 'What the proxy does'],
          rows: [
            ['@Transactional', 'Opens, commits or rolls back'],
            ['@PreAuthorize', 'Checks before the call'],
            ['@Cacheable', 'Looks up and stores results'],
            ['@Retryable', 'Repeats on listed failures'],
            ['@Scheduled', 'Invokes on a trigger'],
            ['@RateLimit', 'Counts and rejects'],
          ],
        },
      },
      {
        id: 'generate',
        title: 'Generate and inspect',
        body: [
          '`jl build` writes proxies under `lib/_jetleaf/proxies/`. `jl proxy` runs only that pass.',
          'Generated proxies are build output. Read them when debugging, but never edit them.',
        ],
        code: {
          filename: 'terminal',
          language: 'bash',
          code: `jl proxy
ls lib/_jetleaf/proxies/`,
        },
      },
      {
        id: 'fails',
        title: 'When interception does nothing',
        body: [
          'Three common causes: the class is not proxyable, the method is called from inside the same object, or the build is stale.',
          'Run `jl build` after changing an annotation, and move self-invocations behind another pod.',
        ],
        note:
          'If an annotation appears to be ignored, check the generated proxy before changing the annotation.',
      },
    ],
    seeAlso: [
      { label: 'Making classes proxyable', to: '/guides/guide/making-classes-proxyable' },
      { label: 'AOT compilation', to: '/docs/core-concepts/aot' },
    ],
  },
  {
    slug: 'making-classes-proxyable',
    title: 'Making your classes proxyable',
    desc: 'The Dart rules the proxy generator checks: class modifiers, inherited members, resolvable supertypes and Interceptable.',
    tags: ['Tooling', 'Dart'],
    time: '25m',
    level: 'Advanced',
    sections: [
      {
        id: 'meaning',
        title: 'What proxyable means',
        body: [
          'The generator must be able to write a class that implements your class public interface in a different library, then forward every member to a delegate.',
          'If it cannot implement every public member safely, it skips the class with a warning. The pod still works. The method annotations do not.',
        ],
      },
      {
        id: 'modifiers',
        title: 'Class modifiers',
        body: [
          'Dart decides where a class can be implemented. The generator respects that.',
        ],
        table: {
          head: ['Declaration', 'Proxyable', 'Why'],
          rows: [
            ['class', 'Yes', 'Can be implemented anywhere'],
            ['abstract class', 'Yes', 'The proxy implements the interface'],
            ['interface class', 'Yes', 'Meant to be implemented'],
            ['final class', 'No', 'Cannot be implemented outside its library'],
            ['sealed class', 'No', 'Same restriction'],
            ['base class', 'No', 'Can only be extended inside its library'],
            ['mixin class', 'No', 'The generator skips it'],
          ],
        },
      },
      {
        id: 'members',
        title: 'Members and supertypes',
        body: [
          'Every public instance member the class inherits must also be visible in the scanned sources. If a supertype from an unscanned package declares public members the class does not re-declare, the proxy cannot implement them safely.',
          'Members every Dart object has (noSuchMethod, toString, hashCode, runtimeType and ==) are ignored. Private members are not part of the interface.',
        ],
      },
      {
        id: 'already',
        title: 'Already Interceptable',
        body: [
          'If the class already mixes in or implements Interceptable, it does not need a wrapper. The generator skips it on purpose.',
        ],
      },
      {
        id: 'examples',
        title: 'Proxyable and not',
        body: ['The difference is usually one modifier or one inherited member.'],
        code: {
          filename: 'lib/services.dart',
          code: `// Proxyable
@Service()
class ReportService {
  final ReportRepository _reports;

  ReportService(this._reports);

  Future<Report> generate() => _reports.build();
}

// Not proxyable: final blocks implementation outside this library
@Service()
final class LockedService {}

// Not proxyable: inherits public members from an unscanned package
@Service()
class PasteService extends ExternalBase {}`,
        },
      },
      {
        id: 'fix',
        title: 'Fixing the warning',
        body: [
          'Remove final, sealed, base or mixin from the class. If the problem is an inherited member, re-declare it, move it to an interface you own, or split the class so the proxied part has no external supertype.',
          'Then run `jl build` and read the warning list. A skipped class is reported by name and reason.',
        ],
      },
    ],
    seeAlso: [
      { label: 'Proxy generation', to: '/guides/guide/proxy-generation' },
      { label: 'Annotation-driven features', to: '/guides/guide/annotation-driven' },
    ],
  },
  {
    slug: 'annotation-driven',
    title: 'Annotation-driven features',
    desc: 'Which Jetleaf modules need an @Enable annotation, and why some annotations do nothing until you add one.',
    tags: ['Configuration'],
    time: '20m',
    level: 'Beginner',
    sections: [
      {
        id: 'why',
        title: 'Why @Enable exists',
        body: [
          'Feature packages ship configuration that must be imported into the application. The `@Enable*` annotation is the import. Without it, the annotation processors and interceptors for that package are not registered.',
        ],
      },
      {
        id: 'table',
        title: 'What enables what',
        body: ['Add the annotation on the application class or a `@Configuration` class.'],
        table: {
          head: ['Module', 'Enable with'],
          rows: [
            ['jetleaf_resource', '@EnableResource()'],
            ['jetleaf_scheduling', '@EnableScheduling()'],
            ['jetleaf_security', '@EnableWebSecurity(), @EnableMethodSecurity()'],
            ['jetleaf_retry', 'Auto-configured'],
            ['jetleaf_validation', 'Auto-configured'],
            ['jetleaf_data', 'Auto-configured'],
          ],
        },
      },
      {
        id: 'build',
        title: 'Then rebuild',
        body: [
          'Enabling a module changes which annotations are processed. Run `jl build` so the generated registries and proxies include the new behavior.',
          'A common failure is adding `@Cacheable` without `@EnableResource()` or without rebuilding. The annotation is present, and nothing happens.',
        ],
        code: {
          filename: 'lib/app.dart',
          code: `@EnableResource()
@EnableScheduling()
@JetleafApplicationStarter()
class App {}`,
        },
      },
    ],
    seeAlso: [
      { label: 'Caching and rate limiting', to: '/guides/guide/caching-rate-limiting' },
      { label: 'Proxy generation', to: '/guides/guide/proxy-generation' },
    ],
  },
  {
    slug: 'monitoring',
    title: 'Monitoring and reports',
    desc: 'Track method performance with @Monitor, read memory analytics and build a MonitoringReport.',
    tags: ['Ecosystem'],
    time: '20m',
    level: 'Beginner',
    sections: [
      {
        id: 'monitor',
        title: 'Annotate the work',
        body: [
          '`@Monitor` on a method records start time, end time, run period, location, memory and error counts. The name is optional and positional.',
        ],
        code: {
          filename: 'lib/import_service.dart',
          code: `@Monitor('import')
Future<void> importFile(File file) async {
  // ...
}`,
        },
      },
      {
        id: 'read',
        title: 'Read the records',
        body: [
          'Inject `MonitoringService` and query by name. `getPerformances()` returns everything recorded so far.',
        ],
        code: {
          filename: 'lib/admin_controller.dart',
          code: `final performance = service.getPerformance('import');

print(performance?.getRunPeriod());
print(performance?.getErrorCounts());`,
        },
      },
      {
        id: 'report',
        title: 'Build a report',
        body: [
          '`getReport()` compiles uptime, process information, memory history and analytics into a `MonitoringReport` you can serialize.',
          'There are no HTTP actuator endpoints. Expose a report through your own controller if you need one, and protect it.',
        ],
      },
    ],
    seeAlso: [{ label: 'Actuator reference', to: '/docs/ecosystem/actuator' }],
  },
];
