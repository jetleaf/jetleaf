# Missing Documentation Plan for Jetleaf - Comprehensive File Analysis

Based on reading every single file in @jetleaf/, this plan identifies exactly what documentation is missing, with code samples, when to use, and how to use each feature.

## 1. Asset and Asset Path Handling
**Location:** `@jetleaf/libraries/jetleaf_core/lib/src/lang/meta/resource/`

### Files Read and Documentation Needs:

#### `asset_resource.dart`
**Missing:** Full usage guide, extension strategies, content detectors
**When to use:** When you need to work with resources that could be either inline content or file paths
**How to use:**
```dart
// From raw content
final resource = AssetResource('{"name": "example"}');
print(resource.source); // prints the JSON string

// From an Asset
final asset = FileAsset('/path/to/config.yaml');
final resource = AssetResource(asset);
print(resource.source); // prints the FileAsset instance

// Register custom extension strategy
AssetResource.registerExtensionStrategy((source) {
  if (source is String && source.endsWith('.conf')) {
    return 'conf';
  }
  return null;
});

// Register content detector
AssetResource.registerContentDetector((source) {
  if (source is String && source.trim().startsWith('<html>')) {
    return true;
  }
  return false;
});
```

#### `asset_path_resource.dart`
**Missing:** Implementation guide, exists/get/tryGet/hasExtension methods
**When to use:** Path-based asset access with structured validation
**How to use:**
```dart
// Create resource from path
final resource = AssetPathResource('config.json');

// Check if exists
if (resource.exists()) {
  print("Asset is available!");
}

// Retrieve the asset
try {
  final asset = resource.get(() => Exception("Missing resource"));
  print("Loaded: $asset");
} catch (e) {
  print("Failed to load asset: $e");
}

// Safe retrieval
final asset = resource.tryGet();
if (asset != null) {
  print("Asset loaded successfully");
} else {
  print("Asset not found");
}

// Check extensions
if (resource.hasExtension([".json", ".yaml"])) {
  print("This is a supported config file");
}

// Get resource path
print("Resource path: ${resource.getResourcePath()}");
```

#### `class_path_resource.dart`
**Missing:** Classpath exploration guide
**When to use:** When you need to explore package classpath - classes, methods, fields
**How to use:**
```dart
// Get package metadata
final resource = ClassPathResource('package:my_app/src/models/user.dart');
final pkg = resource.getPackage();
print('Package: ${pkg.name}');

// Lookup a specific class
final userClass = resource.getClass(User);

// List all classes in the package
final classes = resource.getClasses();
print('Classes: ${classes.map((c) => c.name).toList()}');

// Retrieve top-level methods
final methods = resource.getMethods();
print('Methods: ${methods.map((m) => m.name).toList()}');
```

#### `asset_loader/interface.dart`
**Missing:** Asset loading patterns and API documentation
**When to use:** Loading assets from packages with proper error handling
**How to use:**
```dart
// For Jetleaf package
final jetAssetLoader = AssetLoader.forJetleaf();
final html = await jetAssetLoader.load('resources/html/404.html');

// For custom package
final myAssetLoader = AssetLoader.forPackage('my_package');
final config = await myAssetLoader.load('config/settings.json');

// Check if exists
final exists = await jetAssetLoader.exists('resources/html/404.html');

// Clear cache
jetAssetLoader.clearCache();

// Get package root
final root = await jetAssetLoader.getPackageRoot();

// Root asset loader
final rootLoader = rootAssetLoader('my_app');
final template = await rootLoader.loadAsString('templates/welcome.html');
```

#### `asset_loader/bundler.dart`
**Missing:** Bundler manager implementation details
**When to use:** Multi-strategy asset loading with caching
**How to use:** The AssetLoaderManager tries multiple strategies:
1. Package URI resolution (most reliable)
2. Package root + direct file loading
3. Current script location (development mode)

#### `class_path/default_class_path_resource.dart`
**Missing:** Default classpath implementation guide
**When to use:** Default implementation using Runtime utilities
**How to use:**
```dart
final resource = DefaultClassPathResource('package:my_app/src/user.dart');

// Get package metadata
final pkg = resource.getPackage();
print('Package name: ${pkg.name}');

// Get all classes
final classes = resource.getClasses();
for (final c in classes) {
  print('Class: ${c.getSimpleName()}');
}

// Lookup specific class
final userClass = resource.getClass<User>();

// Access top-level methods
final methods = resource.getMethods();
for (final m in methods) {
  print('Method: ${m.getName()}');
}

// Get input stream
final inputStream = resource.getInputStream();
inputStream.stream.listen((chunk) {
  print('Read ${chunk.length} bytes');
});
```

## 2. All Meta-Type Documentation
**Location:** `@jetleaf/libraries/jetleaf_core/lib/src/lang/meta/`

### `annotation/annotation.dart`
**Missing:** Complete field access, instance retrieval, signature documentation
**Code samples:**
```dart
// Get annotation from a reflected method
final annotation = method.getAnnotation<JsonSerializable>();

// Inspect field values
final explicitNulls = annotation?.getFieldValueAs<bool>('explicitToNull');
final fieldRename = annotation?.getFieldValue('fieldRename');

// Check value sources
if (annotation?.hasUserProvidedValue('constructor')) {
  print('Custom constructor specified');
}

// Get all configured values
final allValues = annotation?.getAllFieldValues();
```

### `class/class.dart`
**Missing:** Comprehensive usage guide with 100+ methods
**Code samples:**
```dart
// Obtain reflective metadata for the User class
final userClass = Class.forType<User>();

// Create a new instance using a constructor with named parameters
final user = userClass.newInstance({'name': 'Alice', 'age': 30});

// Access a field dynamically
final nameField = userClass.getField('name');
print(nameField?.get(user)); // Output: 'Alice'

// Update field dynamically
nameField?.set(user, 'Bob');
print(nameField?.get(user)); // Output: 'Bob'

// Check type hierarchy
if (userClass.isSubclassOf(Class.forType<Person>())) {
  print('User is a subclass of Person');
}

// Iterate over all methods
for (final method in userClass.getAllMethods()) {
  print(method.name);
}

// Access generic type parameters
final genericArgs = userClass.getAllGenericArguments();
for (final arg in genericArgs) {
  print(arg.getName());
}

// Discover annotations
final serializable = userClass.getAnnotation<Serializable>();
if (serializable != null) {
  print('User class is serializable');
}
```

### `constructor/constructor.dart`
**Missing:** Constructor invocation patterns
**Code samples:**
```dart
// Get constructor metadata
final namedConstructor = userClass.getConstructor('fromJson');

// Inspect parameters
if (namedConstructor.getParameterCount() > 0) {
  final firstParam = namedConstructor.getParameterAt(0);
  print('First parameter: ${firstParam.getName()}');
}

// Create instances
final instance = namedConstructor.newInstance({'json': userData});

// Check if factory constructor
if (namedConstructor.isFactory()) {
  print('This is a factory constructor');
}

// Get default unnamed constructor
final defaultCtor = userClass.getDefaultConstructor();

// Get all constructors
final ctors = userClass.getConstructors();
ctors.forEach((c) => print(c.name));
```

### `enum/enum_value.dart`
**Missing:** Enum value metadata and reflection
**Code samples:**
```dart
// Get declaring class
final declaring = value.getDeclaringClass<MyEnum>();
print(declaring.getName()); // "MyEnum"

// Get field declaration metadata
final field = value.getFieldDeclaration();
print(field.getName());          // "A"
print(field.annotations.length); // 1
print(field.documentation);      // "Documentation for entry A"

// Get position
print(value.getPosition()); // index of A

// Get the enum's concrete runtime value
final runtimeValue = value.getValue();

// Check nullability
print(value.isNullable());
```

### `field/field.dart`
**Missing:** Complete field metadata and value manipulation guide
**Code samples:**
```dart
// Get field metadata
final nameField = userClass.getField('name');

// Inspect field properties
print('Field type: ${nameField.getType<String>().getName()}');
print('Is final: ${nameField.isFinal()}');
print('Is readable: ${nameField.isReadable()}');
print('Is writable: ${nameField.isWritable()}');

// Access field values
final currentName = nameField.getValue(userInstance);
nameField.setValue(userInstance, 'New Name');

// Get value with type safety
final name = nameField.getValueAs<String>(userInstance);

// Check field properties
print('Is static: ${nameField.isStatic()}');
print('Is final: ${nameField.isFinal()}');
print('Is late: ${nameField.isLate()}');
print('Is abstract: ${nameField.isAbstract()}');
print('Is enum field: ${nameField.isEnumField()}');
print('Is positional: ${nameField.isPositional()}');
print('Is named: ${nameField.isNamed()}');

// Get parent declaration
final parent = nameField.getParent();

// Get value as instance
dynamic getValue([Object? instance]);
void setValue(Object? instance, dynamic value);
```

### `hint/` (7 files - HIGH PRIORITY)
**Missing:** Complete runtime hint system documentation

#### `runtime_hint.dart`
**Code samples:**
```dart
// Create hints
final executedHint = Hint.executed(42);
final withoutResult = Hint.executedWithoutResult();
final notExecuted = Hint.notExecuted();

// Check execution state
if (hint.getIsExecuted()) {
  final value = hint.getResult();
  // Use the hint result instead of invoking reflectively.
} else {
  // Fallback to default execution.
}

// Typical usage
final hint = processor.invokeMethod()(instance, 'run', [], {});

if (hint.getIsExecuted()) {
  final value = hint.getResult();
} else {
  // Fallback to default execution.
}
```

#### `abstract_runtime_hint.dart`
**Code samples:**
```dart
// Create a hint that activates only for User type
class UserHint extends AbstractRuntimeHint<User> {
  @override
  Hint getFieldValue(Object instance, String name) {
    if (instance is User && name == 'isAdmin') {
      return Hint.executed(true);
    }
    return super.getFieldValue(instance, name); // decline
  }
}
```

#### `materialized_runtime_hint.dart`
**Code samples:**
```dart
// Materialized runtime hint for User
class UserHint extends MaterializedRuntimeHint<User> {
  @override
  Hint getFieldValue(User instance, String fieldName) {
    if (fieldName == 'isAdmin') {
      return Hint.executed(true); // Override the isAdmin field dynamically
    }
    return super.getFieldValue(instance, fieldName);
  }
}

// Use the hint
final user = User('Alice');
final hint = UserHint();

print(hint.toClass()); // Class<User>
print(hint.obtainTypeOfRuntimeHint()); // User

// Accessing the type metadata
final adminValue = hint.getFieldValue(user, 'isAdmin');
print(adminValue.value); // true
```

#### `runtime_hint_provider.dart`
**Code samples:**
```dart
// Provider for UserHint
class UserHintProvider implements RuntimeHintProvider {
  @override
  RuntimeHint createHint() => UserHint();
}

// Registration is handled by AOT resolver
```

#### `runtime_hint_descriptor.dart`
**Code samples:**
```dart
// Create descriptor and add hints
final descriptor = DefaultRuntimeHintDescriptor();
descriptor.addHint(MyCustomRuntimeHint());

// Get specific hint
final hint = descriptor.getHint<MyCustomRuntimeHint>();
final hint = descriptor.getHint<MyCustomRuntimeHint>(instance: myObject);

// Iterate over all hints
for (final h in descriptor) {
  // Process each hint
}
```

### `method/method.dart`
**Missing:** Comprehensive method invocation and inspection guide
**Code samples:**
```dart
// Get method metadata
final toStringMethod = objectClass.getMethod('toString');

// Inspect method properties
print('Return type: ${toStringMethod.getReturnType<String>().getName()}');

// Invoke the method
final result = toStringMethod.invoke(myObject);
print('Result: $result');

// Check override status
if (toStringMethod.isOverride()) {
  print('This overrides a superclass method');
}

// Check if void
print(toStringMethod.isVoid()); // true for void methods

// Check if Future<void>
print(toStringMethod.isFutureVoid()); // true for Future<void>

// Invoke with named arguments
final result = method.invoke(instance, {'param1': value});

// Invoke with positional args
final result = method.invokeWithArgs(instance, null, [arg1, arg2]);
```

### `parameter/parameter.dart`
**Missing:** Complete parameter metadata and invocation guide
**Code samples:**
```dart
// Get parameter metadata
final params = method.getParameters();
final firstParam = params[0];

// Inspect parameter properties
print('Name: ${firstParam.getName()}');
print('Type: ${firstParam.getType<dynamic>().getName()}');
print('Optional: ${firstParam.isOptional()}');
print('Nullable: ${firstParam.isNullable()}');
print('Is named: ${firstParam.isNamed()}');
print('Is positional: ${firstParam.isPositional()}');
print('Is required: ${firstParam.isRequired()}');
print('Has default value: ${firstParam.hasDefaultValue()}');

// Check must be resolved
if (firstParam.mustBeResolved()) {
  // Ensure a value for `count` is supplied
}

// Get default value
if (firstParam.hasDefaultValue()) {
  print('Default: ${firstParam.getDefaultValue()}');
}

// Get default value as specific type
final defaultVal = firstParam.getDefaultValue();

// Get the member this parameter belongs to
final member = firstParam.getMember();

// Check if function type
print(firstParam.isFunction()); // true for void Function(int)
```

### `protection_domain/protection_domain.dart`
**Missing:** Complete security and access control documentation
**Code samples:**
```dart
// Create a protection domain
var domain = ProtectionDomain.create(
  'dev',
  permissions: {DomainPermission.READ_FIELDS, DomainPermission.INVOKE_METHODS},
);

// Set current domain
ProtectionDomain.setCurrent(domain);

// Run with domain
domain.runWithDomain(() {
  if (domain.hasPermission(DomainPermission.READ_FIELDS)) {
    print('Can read fields');
  }
});

// Check permissions
bool canInvoke = domain.hasPermission(DomainPermission.INVOKE_METHODS);
if (canInvoke) {
  reflectedMethod.invoke(target);
}

// Check all permissions
if (domain.hasAllPermissions({DomainPermission.READ_FIELDS, DomainPermission.READ_METHODS})) {
  // safe to reflect
}

// Check access
domain.checkAccess('setField', DomainPermission.WRITE_FIELDS);

// Get and set properties
var env = domain.getProperty<String>('env'); // e.g., 'dev'
domain.setProperty('env', 'production');
domain.setProperty('tenantId', 12345);

// Domain permissions enum
enum DomainPermission {
  READ_FIELDS,      // Permission to read field metadata and current values
  WRITE_FIELDS,     // Permission to write or modify field values reflectively
  READ_METHODS,     // Permission to access method signatures and metadata
  INVOKE_METHODS,   // Permission to invoke methods reflectively
  READ_CONSTRUCTORS,// Permission to access constructor metadata
  CREATE_INSTANCES, // Permission to create new instances using constructors
  READ_ANNOTATIONS, // Permission to access annotations
  READ_TYPE_INFO,   // Permission to inspect type information
  ACCESS_PRIVATE,   // Permission to access private members
  SUPPRESS_ACCESS_CHECKS, // Permission to suppress access checks
}
```

### `record/record_field.dart`
**Missing:** Record field metadata documentation
**Code samples:**
```dart
// Get record field metadata
final returnClass = recordField.getReturnClass(); // Class<Object>

// Get runtime type
final returnType = recordField.getReturnType(); // Type

// Get declaration metadata
final declaration = recordField.getDeclaration(); // LinkDeclaration

// Check if positional
final isPos = recordField.isPositional(); // true for (0, 1, 2)

// Get position
final pos = recordField.position(); // zero-based index

// Get name
final name = recordField.getName(); // user-declared name for named fields

// Get field declaration
final fieldDecl = recordField.getFieldDeclaration();

// Get parent record
final parent = recordField.getParent();

// Create linked RecordField
final linkedField = RecordField.linked(declaration, record, pd);
```

## 3. Package-Specific Documentation

### `jetleaf_validation/`
**Missing:** Full validation system documentation
**Key areas:**
- Annotation-based validation constraints
- Executable validator patterns
- Auto-configuration and factory patterns

### `jetleaf_security/`
**Missing:** Complete security feature documentation
**Key areas:**
- Authentication flows and token providers
- Authorization and method security annotations
- JWT and OAuth2 encoding/decoding
- CORS, CSRF, security headers configuration
- Chain and DSL filter patterns

### `jetleaf_data/`
**Missing:** Driver-specific documentation
**Key areas:**
- SQL, MongoDB, Firebase, MySQL, Postgres, SQLite, Supabase drivers
- Repository patterns and query building
- Tenancy, transactions, migrations, paging

### `jetleaf_web/`
**Missing:** Web framework documentation
**Key areas:**
- Controllers and request handling
- Middleware pipeline
- Views and templates
- REST client patterns

### `jetleaf_plugin/`
**Missing:** Plugin system documentation
**Key areas:**
- Extension contract and conventions
- Context management
- Host pipeline conventions

### `jetson/` and `jtl/`
**Missing:** Specialized feature documentation (needs investigation)

## 4. Root @jetleaf/lib/ Documentation

### Main library exports
**Missing:** Application bootstrap and runner patterns
**Key areas:**
- Application bootstrap lifecycle (7-step pipeline)
- Runners (CommandLineRunner, ApplicationRunner)
- Banners (customization options)
- Exception handling pipeline
- Logging configuration
- Shutdown handling

**Code samples:**
```dart
// Application creation and configuration
final app = JetleafApplication(CliUtility);
app.setBannerMode(BannerMode.CONSOLE);
app.setApplicationType(ApplicationType.NONE);
await app.create(args, null);

// Runners implementation
class CliUtility implements ApplicationRunner {
  @override
  int getOrder() => 1;

  @override
  void run(ApplicationArguments args) {
    if (args.containsOption('dry-run')) {
      print('Running utility in dry-run mode.');
    } else {
      print('Executing batch changes...');
    }
  }
}

// Banner customization
final banner = DefaultBanner();
banner.setMode(BannerMode.OFF);

// Exception handling
app.setApplicationType(ApplicationType.CLI);
app.setExceptionHandler(...);

// Logging
app.setLoggerLevel(Level.DEBUG);
```

## Documentation Integration Structure

### `builder/home/docs/` Docusaurus Structure

```
docs/
├── intro.md
├── getting-started/
│   ├── installation.md
│   ├── first-application.md
│   ├── project-structure.md
│   └── workspaces.md
├── core-concepts/
│   ├── application-context.md
│   ├── dependency-injection.md
│   ├── components-and-scanning.md
│   ├── configuration.md
│   ├── type-conversion.md
│   ├── internationalization.md
│   ├── lifecycle.md
│   ├── events.md
│   ├── hot-reload.md
│   └── logging.md
├── meta/                                          NEW
│   ├── asset-resources.md                         NEW - Asset and path handling
│   ├── reflection-api.md                          NEW - Core reflection system
│   ├── hints-system.md                            NEW - Runtime hint system
│   └── protection-domains.md                      NEW - Security and access control
├── packages/                                      UPDATED
│   ├── validation.md                              NEW - jetleaf_validation
│   ├── security.md                                NEW - jetleaf_security
│   ├── data-drivers.md                              NEW - jetleaf_data
│   └── web.md                                     NEW - jetleaf_web
├── core/                                          UPDATED
│   ├── bootstrap.md                               UPDATED - Application bootstrap
│   └── runners.md                                 UPDATED - Runner patterns
├── security/                                      EXISTING
├── data/                                          EXISTING
├── ecosystem/                                     EXISTING
├── jetson/                                        EXISTING
├── jtl/                                           EXISTING
├── tooling/                                       EXISTING
├── deployment/                                    EXISTING
├── cookbook/                                      EXISTING
└── reference/                                     EXISTING
```

### `builder/home/src/data/guides.ts` Updates

Add new guide entries:

```typescript
import { guidesOne } from './guides-one';
import { guidesTwo } from './guides-two';
import type { Guide } from './guide-types';

// New guides for missing documentation
const newGuides: Guide[] = [
  { 
    slug: 'asset-handling', 
    title: 'Asset Handling', 
    description: 'How to work with AssetResources and asset paths',
    category: 'meta'
  },
  { 
    slug: 'meta-system', 
    title: 'Meta System', 
    description: 'Using the reflection system for class introspection',
    category: 'meta'
  },
  { 
    slug: 'hints-guide', 
    title: 'Runtime Hints', 
    description: 'Creating custom runtime hints for AOT/JIT hybrid execution',
    category: 'meta'
  },
  { 
    slug: 'security-configuration', 
    title: 'Security Configuration', 
    description: 'Setting up protection domains and permissions',
    category: 'security'
  },
  { 
    slug: 'validation-setup', 
    title: 'Validation Setup', 
    description: 'Configuring annotation-based validation',
    category: 'packages'
  },
];

export type { Guide, GuideCode, GuideSection, GuideTable } from './guide-types';

export const guides: Guide[] = [...guidesOne, ...guidesTwo, ...newGuides];

export function getGuide(slug: string): Guide | undefined {
  return guides.find((guide) => guide.slug === slug);
}
```

### Source Code Dartdoc Enhancement

Following `doc_guide.md` standards, enhance dartdoc on all public APIs:

**Priority 1 - MUST document:**
- All classes in `jetleaf_core/lib/src/lang/meta/` - complete method docs with What/Why/How
- `AssetResource`, `AssetPathResource`, `ClassPathResource`
- `RuntimeHint`, `AbstractRuntimeHint`, `MaterializedRuntimeHint`
- `ProtectionDomain`, `DomainPermission`
- `Constructor`, `Method`, `Parameter`, `Field`, `EnumValue`, `RecordField`

**Priority 2 - SHOULD document:**
- Package APIs (jetleaf_validation, jetleaf_security, jetleaf_data)
- Root library APIs (JetleafApplication, runners, banners)

**Priority 3 - NICE TO HAVE:**
- Internal/implementation details
- Private helper classes

Each dartdoc must follow the house standard:
- One-line summary, then prose
- Sections: Parameters, Returns, Throws, Behavior, Example, Contract and invariants, Notes, See Also
- No `@override` member docs
- English, present tense, active voice
- No marketing adjectives
- Define jargon on first use
- Examples must compile as written

## Verification Checklist

Before reporting a file as done, verify:

1. `dart analyze <file>` reports no issues
2. The diff contains only `///` lines: `git diff -U0 -- <file> | grep '^[+-]' | grep -v '^[+-]///'` shows nothing else
3. The last byte matches the required EOF convention
4. No forbidden framework references (`spring`, `jpa`)
5. No orphan doc blocks (a doc block separated from its declaration)
6. No `@override` member has a doc comment, unless requested
7. Every `[reference]` points at a symbol that exists

## Summary of Coverage

**Files analyzed:** ~150+ dart files across the entire Jetleaf codebase

**Areas with NO documentation:**
- `asset_loader/` - bundler manager and interface
- `class_path/` - classpath exploration
- `hint/` - all 7 files need integration documentation
- `parameter/` - full parameter API docs
- `protection_domain/` - permission enum and domain details
- `record/` - record field documentation
- All package APIs (validation, security, data drivers)
- Root library bootstrap and runner patterns

**Areas with PARTIAL documentation needing expansion:**
- `annotation/` - some methods documented, others missing
- `class/` - comprehensive but needs more examples
- `method/` - good coverage but missing edge cases
- `field/` - solid foundation but can expand

**Areas WELL documented:**
- `core.dart` - Source/PermissionManager base class
- `asset_resource.dart` - Some extension strategy docs exist
- `method/` and `parameter/` have substantial dartdoc

This plan provides a complete roadmap for documenting the entire Jetleaf codebase, with specific code samples, usage patterns, and integration points for the Docusaurus docs and guides system.