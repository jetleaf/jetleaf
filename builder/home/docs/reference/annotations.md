---
title: Annotations
description: The Jetleaf annotations grouped by subsystem, from the container and lifecycle to web mapping, data, security, scheduling, validation and Jetson.
---

# Annotations

Jetleaf is configured with annotations, but they are not magic. Each one is metadata that the build records and the runtime reads. This page groups the public ones by what they do.

Two conventions apply throughout:

- Annotations that name a component accept an optional pod name. Without it, the decapitalized class name is used.
- After adding or changing an annotation, run `jl build`. Generated metadata is what the runtime sees.

## Application and entry points

| Annotation | Purpose |
| --- | --- |
| `@JetleafApplicationStarter()` | Marks the root application and enables scanning and auto-configuration. |
| `@JetleafEntry()` | Marks a `void main()` as an application entry for `jl dev`. |
| `@JetleafTest()` | Marks a test entry so the resident VM runner discovers it. |
| `@AutoConfiguration()` | Marks a framework configuration class contributed by a package. |
| `@EnableAutoConfiguration(...)` | Enables auto-configuration, optionally excluding specific classes. |

## Container and injection

| Annotation | Purpose |
| --- | --- |
| `@Component()`, `@Service()`, `@Repository()`, `@Controller()`, `@RestController()` | Stereotypes that make a class a pod. |
| `@Configuration()` | Declares a class with `@Pod` factory methods. |
| `@Pod()` | A factory method whose return value is a pod. Also marks a configuration entry. |
| `@Primary()` | Prefer this candidate when several match a type. |
| `@Qualifier('name')` | Choose a pod by name. |
| `@Lazy()` | Create a singleton on first use instead of at refresh. |
| `@Scope(...)` | Set the pod scope: singleton, prototype or refresh. |
| `@Autowired()` | Inject a field or select a constructor. |
| `@RequiredAll()` | Inject all eligible fields of a class. |
| `@AutowiredIgnore()` | Exclude a field from that injection. |
| `@Value('#{key:default}')` | Inject a configuration value. |
| `@ConfigurationProperty(prefix: ...)` | Bind a group of properties to a typed class. |
| `@Order(n)` | Order filters, listeners, runners and injected collections. |

## Scanning, imports and conditions

| Annotation | Purpose |
| --- | --- |
| `@ComponentScan(...)` | Set scan roots, include and exclude filters, naming and scope resolution. |
| `@Import([ClassType<T>()])` | Import configuration classes explicitly. |
| `@Profile([...])` / `@Profile.not([...])` | Register only when a profile is (or is not) active. |
| `@ConditionalOnProperty(...)` | Register only when a property has a value. |
| `@ConditionalOnProfile([...])` | Explicit profile condition. |
| `@ConditionalOnClass([...])` / `@ConditionalOnMissingClass([...])` | Depend on a type being present. |
| `@ConditionalOnPod([...])` / `@ConditionalOnMissingPod([...])` | Depend on a registered pod. |
| `@ConditionalOnDart(...)` | Depend on a Dart SDK version range. |
| `@ConditionalOnAsset(...)` | Depend on a resource existing. |
| `@ConditionalOnExpression(...)` | Evaluate an expression. |
| `@Conditional(...)` | Use a custom condition class. |

## Lifecycle and events

| Annotation | Purpose |
| --- | --- |
| `@PreConstruct()` | Before injection completes on a pod. |
| `@PostConstruct()` | After a pod is fully initialized. |
| `@PreDestroy()` / `@Cleanup()` | During context close. |
| `@OnEnvironmentPrepared()` | Environment is ready and still mutable. |
| `@OnApplicationStarting()` | Bootstrap context exists. |
| `@OnContextLoaded()` / `@OnContextPrepared()` | Definitions are registered or about to be instantiated. |
| `@OnApplicationStarted()` | Singletons initialized, server and runners about to start. |
| `@OnApplicationReady()` | Fully started. |
| `@OnApplicationStopping()` / `@OnApplicationStopped()` | Shutdown phases. |
| `@OnApplicationFailed()` | Startup failed. |
| `@EventListener([EventType<T>()])` | Receive an application event. |

## Web: controllers and routing

| Annotation | Purpose |
| --- | --- |
| `@RestController([basePath, ignoreContextPath])` | A controller whose return values are serialized. |
| `@Controller()` | A controller whose return values are views. |
| `@RequestMapping(path:, method:, ...)` | The general mapping. |
| `@GetMapping()`, `@PostMapping()`, `@PutMapping()`, `@PatchMapping()`, `@DeleteMapping()` | Shorthand mappings. |
| `@WebView(route, ignoreContextPath, method)` | Map a class directly to a view route. |
| `@CrossOrigin(...)` | CORS for one controller or method. |
| `@Produces([...])` | Offered response media types. |

## Web: request binding

| Annotation | Purpose |
| --- | --- |
| `@PathVariable(value:)` | A URI template variable. |
| `@RequestParam(value:, required:, defaultValue:)` | Query or form parameter. |
| `@RequestHeader(value:)` | Request header. |
| `@CookieValue(value:)` | Cookie. |
| `@RequestBody()` | Deserialized request body. |
| `@RequestPart(value:)` | Multipart part, file or field. |
| `@MatrixVariable(name)` | Matrix variable in a path segment. |
| `@SessionAttribute(name)` | Session attribute. |
| `@RequestAttribute(name)` | Request attribute. |

## Web: responses and errors

| Annotation | Purpose |
| --- | --- |
| `@ResponseStatus(HttpStatus.x)` | Default status for a handler or controller. |
| `@RestControllerAdvice()` | Exception handling for REST controllers. |
| `@ControllerAdvice()` | Exception handling for view controllers. |
| `@ExceptionHandler([ClassType<T>()])` | Map exception types to a handler method. |

## Data

| Annotation | Purpose |
| --- | --- |
| `@Entity({tableName})` | Mark a class as a persisted entity. |
| `@Table(name:, schema:, catalog:)` | Table options. |
| `@Column(name:, nullable:, unique:, length:, ...)` | Column options. |
| `@Id()` / `@GeneratedValue(strategy: ...)` | Identifier and generation. |
| `@Transient()` | Do not persist a field. |
| `@Index(...)` / `@Indexes([...])` | Single or composite indexes. |
| `@CreatedDate()`, `@LastModifiedDate()`, `@CreatedBy()`, `@LastModifiedBy()` | Auditing fields. |
| `@DataVersion()` | Optimistic locking version. |
| `@OneToOne(...)`, `@OneToMany(...)`, `@ManyToOne(...)`, `@ManyToMany(...)` | Relationships. |
| `@Query('...', nativeQuery: ...)` | A declared query, in JQL or native syntax. |
| `@Modifying(...)` | Mark an update or delete query. |
| `@Param('name')` | Bind a method argument to a query placeholder. |
| `@Transactional(...)` | Transaction boundary. |
| `@SchemaMigration()` | Register a `Migration` subclass as a pod for discovery. |

## Security

| Annotation | Purpose |
| --- | --- |
| `@EnableWebSecurity(...)` | Install the web security infrastructure. |
| `@EnableMethodSecurity(...)` | Enable method annotations. |
| `@PreAuthorize('expr')` | Check before the method. |
| `@PostAuthorize('expr')` | Check after the method, with `returnObject`. |
| `@Secured([...])` | Exact authority strings. |
| `@RolesAllowed([...])` | JSR-250 role names. |

## Scheduling, retry, caching and monitoring

| Annotation | Purpose |
| --- | --- |
| `@EnableScheduling()` | Activate scheduled tasks. |
| `@Scheduled(fixedRate:, fixedDelay:, cron:, type:, zone:)` | Run a method on a schedule. |
| `@Cron(expression:, type:, zone:)` | Cron-specific form. |
| `@Retryable(maxAttempts:, backoff:, retryFor:, noRetryFor:, label:, listeners:)` | Retry a method. |
| `@Recover(label:)` | Fallback after retries are exhausted. |
| `@EnableResource()` | Activate caching and rate limiting. |
| `@Cacheable(...)`, `@CachePut(...)`, `@CacheEvict(...)` | Cache operations. |
| `@RateLimit(...)` | Fixed-window quota. |
| `@Monitor([name])` | Record performance for a class or method. |

## Validation

| Annotation | Purpose |
| --- | --- |
| `@Validated([groups])` | Validate a method or parameter. |
| `@Valid([groups])` | Cascade into a nested object. |
| `@Constraint([validators])` | Attach validators to a custom constraint. |
| `@NotNull()`, `@NotEmpty()`, `@NotBlank()` | Presence and emptiness. |
| `@Email()`, `@Size()`, `@Pattern()` | Text rules. |
| `@Min()`, `@Max()`, `@Positive()`, `@Negative()` | Numeric rules. |
| `@InFuture()`, `@InPast()` | Temporal rules. |

## Jetson

| Annotation | Purpose |
| --- | --- |
| `@JsonField(name:, ignore:, required:, defaultValue:)` | Rename, require, default or ignore a field. |
| `@JsonIgnore()` | Exclude a field. |
| `@FromJson(creator)` | Factory used when reading. |
| `@ToJson(converter)` | Function used when writing. |
| `@JsonCreator()` | Mark the creation constructor. |
| `@JsonOutput()` | Mark a getter or method as a serialized property. |
