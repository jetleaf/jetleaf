import 'dart:io';

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template jetleaf_tools_aot_pod_registry_writer_primitive_class_literal}
/// Maps a primitive Dart type name to its `Class<...>()` literal expression.
///
/// The generated registry resolves every constructor parameter to a `Class`
/// handle. Primitive types have no import prefix and never appear in the
/// library-alias maps, so this helper recognises them directly instead of
/// falling back to a qualified-name lookup.
///
/// ### Parameters
/// - [typeName]: the written type name, for example `String` or `int`.
///
/// ### Returns
/// A literal such as `Class<String>()` for `String`, `int`, `double`, `num`
/// or `bool`, and `null` for every other type name.
///
/// ### See Also
/// - [_buildParameterLookup]
/// - [_castTarget]
/// {@endtemplate}
String? _primitiveClassLiteral(String typeName) {
  switch (typeName) {
    case 'String':
      return 'Class<String>()';
    case 'int':
      return 'Class<int>()';
    case 'double':
      return 'Class<double>()';
    case 'num':
      return 'Class<num>()';
    case 'bool':
      return 'Class<bool>()';
  }
  return null;
}

/// Escapes an arbitrary string into a safe single-quoted Dart string literal.
/// {@template jetleaf_tools_aot_pod_registry_writer_dart_string_literal}
/// Escapes an arbitrary string into a safe single-quoted Dart string literal.
///
/// Pod names, qualified type names and configuration expressions are copied
/// into generated source, so they must survive round-tripping through the
/// Dart parser. Backslashes are escaped first, then `$` (to prevent accidental
/// interpolation) and single quotes.
///
/// ### Parameters
/// - [value]: the raw text to embed in generated code.
///
/// ### Returns
/// [value] surrounded by single quotes, with `\`, `$` and `'` escaped.
///
/// ### Example
/// ```dart
/// _dartStringLiteral(r"a$b"); // returns r"'a\$b'"
/// ```
/// {@endtemplate}
String _dartStringLiteral(String value) {
  final escaped = value
    .replaceAll('\\', '\\\\')
    .replaceAll(r'$', r'\$')
    .replaceAll("'", r"\'");
  return "'$escaped'";
}

/// {@template jetleaf_tools_aot_pod_registry_writer}
/// Generates the AOT pod sub-registry for one package.
///
/// [AotPodRegistryWriter] is an [AotSubRegistrarWriter] that turns the
/// analyzed class declarations of a package into a `registry_pods.g.dart`
/// part file. The file contains a single registration function: it registers
/// every pod definition with the [DefaultListablePodFactory] and wires each
/// constructor parameter to a concrete `factory.get(...)` or
/// `factory.getPod(...)` lookup.
///
/// The generated code is what makes a Jetleaf application work in a compiled
/// (AOT) build, where the container has no access to runtime reflection: it
/// cannot enumerate constructor parameters, resolve a type from a name, or
/// invoke `@PostConstruct` / `@PreDestroy` methods. The writer closes that gap
/// by emitting strongly typed async closures instead.
///
/// ### What gets emitted
/// - One [RootPodDefinition] per pod class, with an instance supplier, an
///   optional init/destroy invoker, scope, primary flag and lazy flag.
/// - One definition per `@Pod` factory method declared by a configuration
///   class, including a qualified `<configuration>.<method>` alias when the
///   preferred name is already taken.
/// - Optional profile guards around definitions that carry `@Profile`.
///
/// ### How classes are selected
/// A class is written when [isPodComponent] accepts it. That check follows
/// stereotype annotations through meta-annotations with
/// [matchesOrExtendsAnnotation], so a custom `@MyService` that is annotated
/// with `@Service` is treated like `@Service` itself. Conditional classes are
/// deliberately left to runtime evaluation.
///
/// ### See Also
/// - [AotSubRegistrarWriter]
/// - [write]
/// - [isPodComponent]
/// - [matchesOrExtendsAnnotation]
/// {@endtemplate}
final class AotPodRegistryWriter extends AotSubRegistrarWriter {
  /// {@template jetleaf_tools_aot_pod_registry_writer_constructor}
  /// Creates a stateless AOT pod registry writer.
  ///
  /// The writer keeps no mutable state between calls: every name set and
  /// buffer is local to [write], so a single instance can generate several
  /// packages in sequence. It is `const` so callers can share one instance.
  /// {@endtemplate}
  const AotPodRegistryWriter();

  /// {@template jetleaf_tools_aot_pod_registry_writer_component_name}
  /// The runtime type name of the `@Component` annotation.
  ///
  /// Computed from a real annotation instance so the name matches what the
  /// analyzer reports for `component.getAnnotations()`, including any
  /// library prefixing. It is part of [_podStereotypes] and is consulted when
  /// resolving an explicit pod name from a component annotation.
  /// {@endtemplate}
  String get _componentName => const Component().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_service_name}
  /// The runtime type name of the `@Service` annotation.
  ///
  /// A stereotype recognised by [_podStereotypes], and one of the annotations
  /// whose `value` can supply a pod name in [_resolvePodName].
  /// {@endtemplate}
  String get _serviceName => const Service().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_repository_name}
  /// The runtime type name of the `@Repository` annotation.
  ///
  /// A stereotype recognised by [_podStereotypes]. The name is also why
  /// [isPodComponent] checks stereotypes before the annotation-definition
  /// heuristic: a repository contract can share a simple name with the
  /// annotation.
  /// {@endtemplate}
  String get _repositoryName => const Repository().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_configuration_name}
  /// The runtime type name of the `@Configuration` annotation.
  ///
  /// Marks a class as a pod and as a source of `@Pod` factory methods, which
  /// [write] emits separately. Used by [_isConfiguration] and
  /// [_podStereotypes].
  /// {@endtemplate}
  String get _configurationName => const Configuration().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_auto_configuration_name}
  /// The runtime type name of the `@AutoConfiguration` annotation.
  ///
  /// Treated exactly like `@Configuration` by [_isConfiguration], but kept
  /// separate so auto-configuration classes are recognised even when the
  /// annotation does not extend the plain configuration one.
  /// {@endtemplate}
  String get _autoConfigurationName => const AutoConfiguration().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_pod_name}
  /// The runtime type name of the `@Pod` annotation.
  ///
  /// The most general stereotype: any class annotated with it (or a
  /// meta-annotation extending it) is a pod. It also marks factory methods
  /// inside configuration classes, which [write] scans separately.
  /// {@endtemplate}
  String get _podName => const Pod().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_configuration_property_name}
  /// The runtime type name of the `@ConfigurationProperty` annotation.
  ///
  /// Included in [_podStereotypes] because a configuration-properties class
  /// is a pod, but skipped by [_isConfigurationOrConditional] so it is not
  /// mistaken for a conditional marker.
  /// {@endtemplate}
  String get _configurationPropertyName => const ConfigurationProperty().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_lazy_name}
  /// The runtime type name of the `@Lazy` annotation.
  ///
  /// [write] checks it on a component to set `lifecycle.isLazy` on the
  /// generated definition.
  /// {@endtemplate}
  String get _lazyName => const Lazy().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_scope_name}
  /// The runtime type name of the `@Scope` annotation.
  ///
  /// A real `@Scope('singleton')` instance is used only to obtain the type
  /// name. Scope values are then read from the annotation's user-provided
  /// values by [_scopeDesignExpression] and [_scopeDesignExpressionForMethod].
  /// {@endtemplate}
  String get _scopeName => const Scope('singleton').runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_primary_name}
  /// The runtime type name of the `@Primary` annotation.
  ///
  /// [write] checks it on components and on `@Pod` factory methods to set
  /// `design.isPrimary` on the generated definition, so AOT resolution picks
  /// the same candidate a reflective container would.
  /// {@endtemplate}
  String get _primaryName => const Primary().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_named_name}
  /// The runtime type name of the `@Named` annotation.
  ///
  /// `@Named` wins over every other naming source: [_resolvePodName] uses it
  /// for components and [_podMethodPreferredName] uses it for factory
  /// methods.
  /// {@endtemplate}
  String get _namedName => const Named('').runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_post_construct_name}
  /// The runtime type name of the `@PostConstruct` annotation.
  ///
  /// The only entry of [_postConstructNames]; [_buildInitInvoker] looks for it
  /// on no-argument methods.
  /// {@endtemplate}
  String get _postConstructName => const PostConstruct().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_pre_destroy_name}
  /// The runtime type name of the `@PreDestroy` annotation.
  ///
  /// The only entry of [_preDestroyNames]; [_buildDestroyInvoker] looks for it
  /// on no-argument methods.
  /// {@endtemplate}
  String get _preDestroyName => const PreDestroy().runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_reflectable_name}
  /// The literal name of the `ReflectableAnnotation` marker.
  ///
  /// Annotation classes implement or extend this marker, so
  /// [isAnnotationClass] walks a component's supertypes looking for it. It is
  /// a string constant rather than a runtime type because the marker is a
  /// contract, not an annotation.
  /// {@endtemplate}
  String get _reflectableName => "ReflectableAnnotation";
  /// {@template jetleaf_tools_aot_pod_registry_writer_conditional_name}
  /// The runtime type name of the base `Conditional` annotation.
  ///
  /// [_isConfigurationOrConditional] treats any annotation whose name starts
  /// with this value as conditional, which covers the whole `ConditionalOn*`
  /// family without listing each one.
  /// {@endtemplate}
  String get _conditionalName => Conditional([]).runtimeType.toString();
  /// {@template jetleaf_tools_aot_pod_registry_writer_controller_name}
  /// The literal simple name of the `Controller` annotation.
  ///
  /// Stored as a plain string because controllers are recognised by simple
  /// name during scanning; it is part of [_podStereotypes] and
  /// [_resolvePodName].
  /// {@endtemplate}
  String get _controllerName => 'Controller';
  /// {@template jetleaf_tools_aot_pod_registry_writer_rest_controller}
  /// The literal simple name of the `RestController` annotation.
  ///
  /// A REST controller is a controller stereotype, so it is included in
  /// [_podStereotypes] and in the naming sources of [_resolvePodName].
  /// {@endtemplate}
  String get _restController => 'RestController';
  /// {@template jetleaf_tools_aot_pod_registry_writer_value_name}
  /// The runtime type name of the `@Value` annotation.
  ///
  /// [_valueExpression] uses it to detect parameters bound to a configuration
  /// expression, which are then resolved through `_resolveConfigValue` rather
  /// than a pod lookup.
  /// {@endtemplate}
  String get _valueName => const Value('').runtimeType.toString();

  /// {@template jetleaf_tools_aot_pod_registry_writer_pod_stereotypes}
  /// Known stereotype annotation names that qualify a class as an IoC Pod.
  ///
  /// The set mixes runtime-derived names (for example [_componentName]) with
  /// literal simple names that come from other packages. [isPodComponent]
  /// passes it to [matchesOrExtendsAnnotation], so a custom annotation that
  /// extends any entry also qualifies.
  ///
  /// ### Returns
  /// A fresh set on each access; callers may not mutate shared state.
  /// {@endtemplate}
  Set<String> get _podStereotypes => {
    _componentName,
    _serviceName,
    _repositoryName,
    _controllerName,
    _restController,
    _configurationName,
    _autoConfigurationName,
    _podName,
    'JetleafApplicationStarter',
    _configurationPropertyName,
  };

  /// {@template jetleaf_tools_aot_pod_registry_writer_configuration_and_conditional_names}
  /// Conditional annotations whose enclosing definitions are not emitted as
  /// unconditional AOT pods.
  ///
  /// When a component carries one of these (directly or through a
  /// meta-annotation), [_isConfigurationOrConditional] rejects it so the
  /// condition is evaluated at runtime instead of being frozen into the
  /// generated registry. `@Configuration` and `@AutoConfiguration` are
  /// intentionally absent: registering them is what lets their pod methods be
  /// discovered.
  ///
  /// ### Returns
  /// A fresh set on each access.
  /// {@endtemplate}
  Set<String> get _configurationAndConditionalNames => {
    _conditionalName,
    ConditionalOnProperty().runtimeType.toString(),
    ConditionalOnClass().runtimeType.toString(),
    ConditionalOnMissingClass().runtimeType.toString(),
    ConditionalOnPod().runtimeType.toString(),
    ConditionalOnMissingPod().runtimeType.toString(),
    ConditionalOnExpression(Object()).runtimeType.toString(),
    'ConditionalOnWebApplication',
    'ConditionalOnNotWebApplication',
  };

  /// {@template jetleaf_tools_aot_pod_registry_writer_post_construct_names}
  /// Supported lifecycle initialization annotation identifiers.
  ///
  /// [_buildInitInvoker] matches no-argument methods against this set. It
  /// currently holds only [_postConstructName], but is a set so more aliases
  /// can be recognised without changing the invoker.
  ///
  /// ### Returns
  /// A fresh set on each access.
  /// {@endtemplate}
  Set<String> get _postConstructNames => {
    _postConstructName,
  };

  /// {@template jetleaf_tools_aot_pod_registry_writer_pre_destroy_names}
  /// Supported lifecycle destruction annotation identifiers.
  ///
  /// [_buildDestroyInvoker] matches no-argument methods against this set. It
  /// currently holds only [_preDestroyName].
  ///
  /// ### Returns
  /// A fresh set on each access.
  /// {@endtemplate}
  Set<String> get _preDestroyNames => {_preDestroyName};

  /// {@template jetleaf_tools_aot_pod_registry_writer_matches_or_extends_annotation}
  /// Recursively determines whether [annName] directly matches any name in [targets],
  /// or if its class declaration in [classByName] inherits, implements, or is
  /// meta-annotated with any target in [targets].
  ///
  /// Annotation identity in Dart is not nominal: `@Service` may be a
  /// meta-annotation on a custom annotation, or an annotation class may
  /// implement a marker. This walk makes stereotype checks honour that, so the
  /// AOT writer treats a custom annotation exactly like the built-in one it
  /// extends.
  ///
  /// ### Parameters
  /// - [annName]: the simple name of the annotation being tested.
  /// - [targets]: the annotation names that count as a match.
  /// - [classByName]: index of known class declarations, used to follow
  ///   supertypes and meta-annotations.
  /// - [visited]: names already explored; omit it on the first call. It is
  ///   shared across recursive branches to prevent infinite loops in cyclic
  ///   meta-annotation graphs.
  ///
  /// ### Returns
  /// `true` as soon as [annName] is a target or reaches one through its
  /// superclass, interfaces or annotations; `false` otherwise, including when
  /// [annName] has no declaration in [classByName].
  ///
  /// ### Behavior
  /// The search is depth-first. A name is marked visited before its
  /// declaration is inspected, so a cycle terminates instead of overflowing
  /// the stack.
  /// {@endtemplate}
  bool matchesOrExtendsAnnotation(
    String annName,
    Set<String> targets,
    Map<String, ClassDeclaration> classByName, [
    Set<String>? visited,
  ]) {
    if (targets.contains(annName)) return true;
    final v = visited ?? <String>{};
    if (!v.add(annName)) return false;

    final decl = classByName[annName];
    if (decl == null) return false;

    final superClass = decl.getSuperClass();
    if (superClass != null) {
      if (matchesOrExtendsAnnotation(superClass.getName(), targets, classByName, v)) {
        return true;
      }
    }

    for (final iface in decl.getInterfaces()) {
      if (matchesOrExtendsAnnotation(iface.getName(), targets, classByName, v)) {
        return true;
      }
    }

    for (final metaAnn in decl.getAnnotations()) {
      if (matchesOrExtendsAnnotation(metaAnn.getName(), targets, classByName, v)) {
        return true;
      }
    }

    return false;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_is_annotation_class}
  /// Returns `true` if [component] represents a metadata annotation class
  /// (directly extends or implements `ReflectableAnnotation`).
  ///
  /// Annotation classes are excluded from IoC pod registration: they describe
  /// other declarations rather than being instantiable services, so emitting a
  /// pod for them would pollute the container.
  ///
  /// ### Parameters
  /// - [component]: the class declaration being classified.
  /// - [classByName]: index of known declarations, used to walk supertypes.
  /// - [visited]: names already explored; omit it on the first call.
  ///
  /// ### Returns
  /// `true` when the class, or any superclass or interface reachable from it,
  /// is the `ReflectableAnnotation` marker. `false` otherwise.
  ///
  /// ### Behavior
  /// The walk follows superclasses and interfaces recursively, sharing
  /// [visited] so cyclic hierarchies terminate.
  ///
  /// ### See Also
  /// - [isPodComponent]
  /// {@endtemplate}
  bool isAnnotationClass(ClassDeclaration component, Map<String, ClassDeclaration> classByName, [
    Set<String>? visited,
  ]) {
    final name = component.getName();
    if (name == _reflectableName) return true;
    final v = visited ?? <String>{};
    if (!v.add(name)) return false;

    final superClass = component.getSuperClass();
    if (superClass != null) {
      final superName = superClass.getName();
      if (superName == _reflectableName) return true;
      final superDecl = classByName[superName];
      if (superDecl != null && isAnnotationClass(superDecl, classByName, v)) {
        return true;
      }
    }

    for (final iface in component.getInterfaces()) {
      final ifaceName = iface.getName();
      if (ifaceName == _reflectableName) return true;
      final ifaceDecl = classByName[ifaceName];
      if (ifaceDecl != null && isAnnotationClass(ifaceDecl, classByName, v)) {
        return true;
      }
    }

    return false;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_is_pod_component}
  /// Determines whether [component] qualifies as an instantiable IoC pod component.
  ///
  /// A class is a pod when it is concrete, carries a pod stereotype (directly
  /// or through a meta-annotation) and is not guarded by a conditional
  /// annotation. This is the gate [write] applies before emitting anything.
  ///
  /// ### Parameters
  /// - [component]: the class declaration to classify.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations; defaults to an empty map.
  ///
  /// ### Returns
  /// `false` if:
  /// - The component is abstract
  /// - The component is guarded by a conditional annotation (evaluated at runtime)
  /// - The component is an annotation definition
  /// - The component lacks a recognized pod stereotype
  ///
  /// `true` when a direct pod stereotype is found, even if the class would
  /// otherwise look like an annotation.
  ///
  /// ### Behavior
  /// A direct pod stereotype is decisive and is checked before the
  /// annotation-definition heuristic. This avoids a false negative when a
  /// component's ancestry shares a simple name with an annotation: for
  /// example a repository contract may resolve to the `@Repository`
  /// annotation instead of the repository interface.
  ///
  /// ### See Also
  /// - [isAnnotationClass]
  /// - [_isConfigurationOrConditional]
  /// {@endtemplate}
  bool isPodComponent(ClassDeclaration component, [Map<String, ClassDeclaration> classByName = const {}]) {
    if (component.getIsAbstract()) return false;
    if (_isConfigurationOrConditional(component, classByName)) return false;

    // A direct pod stereotype is decisive. Checking it before the annotation-
    // definition heuristic avoids a false negative when a component's ancestry
    // shares a simple name with an annotation: `JetleafRepository` eventually
    // names `Repository`, and the simple-name index may resolve that to the
    // `@Repository` annotation instead of the `Repository<T, ID>` contract.
    for (final annotation in component.getAnnotations()) {
      final name = annotation.getName();
      if (matchesOrExtendsAnnotation(name, _podStereotypes, classByName)) {
        return true;
      }
    }

    if (isAnnotationClass(component, classByName)) return false;
    return false;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_is_configuration_or_conditional}
  /// Returns `true` if [component] carries a conditional marker.
  ///
  /// Conditional components must not be emitted as unconditional AOT pods,
  /// because their presence depends on runtime state (properties, classpath,
  /// active pods, profiles, and so on). `@Configuration` and
  /// `@AutoConfiguration` are intentionally accepted as non-conditional:
  /// registering their definitions is what lets
  /// `ConfigurationClassPostProcessor` discover and process their pod methods.
  ///
  /// ### Parameters
  /// - [component]: the class declaration to inspect.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// `true` when an annotation is a conditional marker (name prefixed by
  /// [_conditionalName] or matching [_configurationAndConditionalNames]),
  /// `false` otherwise.
  ///
  /// ### Behavior
  /// `@ConfigurationProperty` is skipped explicitly, so a properties class is
  /// still treated as a plain pod. The first matching annotation wins.
  ///
  /// ### See Also
  /// - [isPodComponent]
  /// {@endtemplate}
  bool _isConfigurationOrConditional(ClassDeclaration component, Map<String, ClassDeclaration> classByName) {
    for (final annotation in component.getAnnotations()) {
      final name = annotation.getName();
      if (name == _configurationPropertyName) {
        continue;
      }

      if (name.startsWith(_conditionalName) || matchesOrExtendsAnnotation(name, _configurationAndConditionalNames, classByName)) {
        return true;
      }
    }

    return false;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_write}
  /// Writes `registry_pods.g.dart` for [packageName] into [packageDir] if any pod components exist.
  ///
  /// Scans [components], resolves pod names, constructs asynchronous instance suppliers
  /// with factory lookups, and registers [RootPodDefinition] entries into the container.
  /// Configuration classes are handled in a second pass: their `@Pod` factory
  /// methods are emitted as definitions whose `factoryMethod` points back at
  /// the configuration pod and method.
  ///
  /// ### Parameters
  /// - [packageDir]: directory that receives the generated file; created
  ///   recursively when missing.
  /// - [packageName]: package being generated. It becomes the function-name
  ///   suffix and appears in the generated header.
  /// - [components]: class declarations to consider. Only those accepted by
  ///   [isPodComponent] and inside the effective component-scan roots are
  ///   emitted as pods.
  /// - [libraryAliases]: maps a library URI to the import prefix used in the
  ///   generated part file.
  /// - [classToPrefix]: maps a simple class name to an import prefix when the
  ///   type reference itself has no usable library URI.
  /// - [usedPodNames]: names already claimed elsewhere. It is both read and
  ///   mutated: a colliding pod name is prefixed with its library alias, and
  ///   every emitted name is added so later packages do not reuse it.
  /// - [classByName]: index of known declarations used for meta-annotation
  ///   resolution; defaults to an empty map.
  /// - [podMethodByReturnType]: maps a return type name to the pod name of the
  ///   factory method that produces it, used to resolve parameters that have no
  ///   direct class handle; defaults to an empty map.
  ///
  /// ### Returns
  /// The generated top-level registration function name (e.g.
  /// `_registerPods_my_package`), or `null` if no pod components were
  /// discovered in this package. A `null` result also means no file was
  /// written.
  ///
  /// ### Throws
  /// Propagates filesystem errors from creating [packageDir] or writing the
  /// generated file.
  ///
  /// ### Behavior
  /// - Definitions are guarded by `factory.containsDefinition(...)`, so the
  ///   registry can run against a partially populated factory.
  /// - Profile-scoped components are wrapped in a `_matchesProfile` check.
  /// - Factory methods are registered under their preferred name and, when it
  ///   differs from an existing definition, under a `<configuration>.<method>`
  ///   qualified name as well.
  /// - The helper `_isSameFactoryMethod` is emitted only when at least one
  ///   factory-method pod was generated.
  ///
  /// ### See Also
  /// - [isPodComponent]
  /// - [matchesOrExtendsAnnotation]
  /// {@endtemplate}
  Future<String?> write({
    required Directory packageDir,
    required String packageName,
    required List<ClassDeclaration> components,
    required Map<String, String> libraryAliases,
    required Map<String, String> classToPrefix,
    required Set<String> usedPodNames,
    Map<String, ClassDeclaration> classByName = const {},
    Map<String, String> podMethodByReturnType = const {},
  }) async {
    final scanRoots = resolveEffectiveComponentScanRoots(components);
    final podComponents = components.where((c) {
      if (!isPodComponent(c, classByName)) return false;
      // Component scan roots: register only classes in the declared packages.
      if (scanRoots != null && !isComponentScanned(c, scanRoots)) return false;
      return true;
    }).toList();
    if (podComponents.isEmpty) return null;

    final fnName = '_registerPods_${sanitizePackageIdentifier(packageName)}';
    final buffer = StringBuffer();
    final factoryMethodBuffer = StringBuffer();
    var factoryMethodPodsEmitted = 0;

    writeNestedPartHeader(buffer, 'AOT Pods Sub-Registry for [$packageName]');
    buffer.writeln('Future<void> $fnName(DefaultListablePodFactory factory, Set<String> activeProfiles) async {');

    for (final component in podComponents) {
      final className = component.getName();
      final libraryUri = component.getLibrary().getUri();
      final profile = _profileCondition(component, classByName);

      String prefix = '';
      if (libraryUri.isNotEmpty && !libraryUri.startsWith(Constant.DART_URI_PREFIX)) {
        prefix = libraryAliases[libraryUri] != null ? '${libraryAliases[libraryUri]}.' : '';
      }

      var podName = _resolvePodName(component, classByName);
      if (usedPodNames.contains(podName)) {
        final aliasName = libraryAliases[libraryUri] ?? 'dup';
        podName = '${aliasName}_$podName';
      }
      usedPodNames.add(podName);

      final supplierCode = _buildInstanceSupplier(
        component,
        prefix,
        className,
        classToPrefix,
        podMethodByReturnType,
        libraryAliases,
      );
      final initInvokerCode = _buildInitInvoker(component, prefix, className, classByName);
      final destroyInvokerCode = _buildDestroyInvoker(component, prefix, className, classByName);

      final isLazy = _hasAnnotation(component, {_lazyName}, classByName);
      final isPrimary = _hasAnnotation(component, {_primaryName}, classByName);
      final scopeDesign = _scopeDesignExpression(component, classByName);
      final definitionArguments = <String>[
        "      type: Class<$prefix$className>.fromQualifiedName('${escapeDartStringLiteral(component.getQualifiedName())}'),",
        if (supplierCode != null) '      instanceSupplier: $supplierCode,',
        if (initInvokerCode != null) '      initMethodInvoker: $initInvokerCode,',
        if (destroyInvokerCode != null) '      destroyMethodInvoker: $destroyInvokerCode,',
      ];
      final definitionCascades = <String>[
        "      ..name = '${escapeDartStringLiteral(podName)}'",
        if (scopeDesign != null) '      ..scope = $scopeDesign',
        '      ..design.isPrimary = $isPrimary',
        '      ..lifecycle.isLazy = $isLazy',
      ];
      if (profile != null) {
        buffer.writeln(
          '  if (_matchesProfile(activeProfiles, ${_profileList(profile.profiles)}, ${profile.negate})) {',
        );
      }
      buffer.writeln('''  if (!factory.containsDefinition('${escapeDartStringLiteral(podName)}')) {
    await factory.registerDefinition('${escapeDartStringLiteral(podName)}', RootPodDefinition(
${definitionArguments.join('\n')}
    )
${definitionCascades.join('\n')}
    );
  }''');
      if (profile != null) {
        buffer.writeln('  }');
      }
    }

    // Configuration factory methods are pods too. In pure AOT mode there is no
    // reflection metadata for ConfigurationClassPostProcessor to discover them, so they are emitted statically.
    for (final component in components) {
      if (!_isConfiguration(component, classByName)) continue;

      final configurationProfile = _profileCondition(component, classByName);
      final configurationName = _resolvePodName(component, classByName);
      final configurationUri = component.getLibrary().getUri();
      final configurationPrefix = libraryAliases[configurationUri] != null
        ? '${libraryAliases[configurationUri]}.'
        : '';

      for (final method in component.getMethods()) {
        if (!method.getAnnotations().any((annotation) => matchesOrExtendsAnnotation(annotation.getName(), {_podName}, classByName))) {
          continue;
        }

        // `@Pod` methods returning `Future<X>` are registered under the
        // completeness type `X` — fall out of `Future` whose runtime value
        // is awaited by the container before the pod is published (matching
        // `isAsync ? componentType() : getReturnClass()` in `AnnotatedPodMethodBuilder`).
        final returnType = method.getReturnType();
        final effectiveReturnType = method.isAsynchronous() && returnType.getTypeArguments().length == 1
          ? returnType.getTypeArguments().first
          : returnType;
        final returnTypeName = effectiveReturnType.getName();
        final returnTypePrefix = _typeReferencePrefix(effectiveReturnType, libraryAliases) ?? classToPrefix[returnTypeName];
        final supplierCode = _buildPodMethodSupplier(
          component,
          method,
          configurationPrefix,
          classToPrefix,
          podMethodByReturnType,
          libraryAliases,
          classByName,
        );

        final canEmitType = returnTypeName.isNotEmpty && (returnTypePrefix != null || effectiveReturnType.getPointerQualifiedName().isNotEmpty);

        if (!canEmitType || supplierCode == null) {
          continue;
        }

        final preferredName = _podMethodPreferredName(method, classByName);
        final qualifiedName = '$configurationName.${method.getName()}';
        if (usedPodNames.contains(qualifiedName)) {
          continue;
        }
        usedPodNames.add(qualifiedName);
        usedPodNames.add(preferredName);

        final methodIsPrimary = _methodHasAnnotation(method, {_primaryName}, classByName);
        final scopeDesign = _scopeDesignExpressionForMethod(method, classByName);
        final factoryMethodCascades = <String>[
          if (scopeDesign != null) '        ..scope = $scopeDesign',
          "        ..factoryMethod = FactoryMethodDesign('${escapeDartStringLiteral(configurationName)}', '${escapeDartStringLiteral(method.getName())}')",
          '        ..design.isPrimary = $methodIsPrimary',
        ];

        final effectiveReturnTypeRef = returnTypePrefix != null
          ? 'Class<$returnTypePrefix$returnTypeName>()'
          : 'Class.fromQualifiedName(\'${escapeDartStringLiteral(effectiveReturnType.getPointerQualifiedName())}\')';

        if (configurationProfile != null) {
          factoryMethodBuffer.writeln(
            '  if (_matchesProfile(activeProfiles, ${_profileList(configurationProfile.profiles)}, ${configurationProfile.negate})) {',
          );
        }
        factoryMethodBuffer.writeln('''  if (!factory.containsDefinition('${escapeDartStringLiteral(preferredName)}')) {
      await factory.registerDefinition('${escapeDartStringLiteral(preferredName)}', RootPodDefinition(
        type: $effectiveReturnTypeRef,
        instanceSupplier: $supplierCode,
      )
        ..name = '${escapeDartStringLiteral(preferredName)}'
${factoryMethodCascades.join('\n')}
      );
    } else if (!_isSameFactoryMethod('${escapeDartStringLiteral(preferredName)}', '${escapeDartStringLiteral(configurationName)}', '${escapeDartStringLiteral(method.getName())}') && !factory.containsDefinition('${escapeDartStringLiteral(qualifiedName)}')) {
      await factory.registerDefinition('${escapeDartStringLiteral(qualifiedName)}', RootPodDefinition(
        type: $effectiveReturnTypeRef,
        instanceSupplier: $supplierCode,
      )
        ..name = '${escapeDartStringLiteral(qualifiedName)}'
${factoryMethodCascades.join('\n')}
      );
    }''');
        if (configurationProfile != null) {
          factoryMethodBuffer.writeln('  }');
        }
        factoryMethodPodsEmitted++;
      }
    }

    if (factoryMethodPodsEmitted > 0) {
      buffer.writeln('''  bool _isSameFactoryMethod(String name, String configPod, String method) {
    try {
      final def = factory.getDefinition(name);
      return def.factoryMethod.podName == configPod && def.factoryMethod.methodName == method;
    } catch (_) {
      return false;
    }
  }
''');
      buffer.write(factoryMethodBuffer.toString());
    }

    buffer.writeln('}');

    if (!packageDir.existsSync()) {
      packageDir.createSync(recursive: true);
    }
    final file = File('${packageDir.path}/${Constant.REGISTRY_PODS_FILE_NAME}');
    await file.writeAsString(buffer.toString());
    return fnName;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_is_configuration}
  /// Returns `true` when [component] is a configuration class.
  ///
  /// A class counts as configuration when one of its annotations is (or
  /// extends) `@AutoConfiguration` or `@Configuration`. [write] uses it to run
  /// the second pass that emits `@Pod` factory methods, which the runtime
  /// would otherwise discover reflectively.
  ///
  /// ### Parameters
  /// - [component]: the class declaration to inspect.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// `true` for a configuration or auto-configuration class, `false`
  /// otherwise.
  /// {@endtemplate}
  bool _isConfiguration(ClassDeclaration component, Map<String, ClassDeclaration> classByName) {
    for (final annotation in component.getAnnotations()) {
      if (matchesOrExtendsAnnotation(annotation.getName(), {_autoConfigurationName}, classByName)) {
        return true;
      }

      if (matchesOrExtendsAnnotation(annotation.getName(), {_configurationName}, classByName)) {
        return true;
      }
    }

    return false;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_method_has_annotation}
  /// Checks whether [method] carries an annotation within [targets] (or extends/meta-annotates to one).
  ///
  /// Used to detect [Primary] (and any future stereotype markers) on factory
  /// `@Pod` methods so that generated AOT pods honour the same semantics as
  /// their reflective counterparts.
  ///
  /// ### Parameters
  /// - [method]: the factory method to inspect.
  /// - [targets]: annotation names that count as a match.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// `true` if at least one annotation on the method matches, `false`
  /// otherwise.
  /// {@endtemplate}
  bool _methodHasAnnotation(MethodDeclaration method, Set<String> targets, Map<String, ClassDeclaration> classByName) {
    for (final annotation in method.getAnnotations()) {
      final name = annotation.getName();
      if (matchesOrExtendsAnnotation(name, targets, classByName)) {
        return true;
      }
    }

    return false;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_scope_design_expression}
  /// Resolves the `@Scope` annotation on [component] into generated code.
  ///
  /// If [component] carries an annotation that is (or extends) `@Scope`,
  /// returns a `ScopeDesign.type('…')` expression to embed in the generated
  /// definition; returns `null` when no scope annotation is present. The
  /// actual value is read and normalised by [_scopeDesignFromValues].
  ///
  /// ### Parameters
  /// - [component]: the class declaration whose scope is resolved.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// A `ScopeDesign.type('…')` expression, or `null` when the component is
  /// unscoped or the scope annotation carries no usable value.
  ///
  /// ### See Also
  /// - [_scopeDesignExpressionForMethod]
  /// - [_scopeDesignFromValues]
  /// {@endtemplate}
  String? _scopeDesignExpression(ClassDeclaration component, Map<String, ClassDeclaration> classByName) {
    for (final annotation in component.getAnnotations()) {
      final name = annotation.getName();
      if (!matchesOrExtendsAnnotation(name, {_scopeName}, classByName)) continue;
      final values = annotation.getUserProvidedValues();
      return _scopeDesignFromValues(values);
    }

    return null;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_scope_design_expression_for_method}
  /// If [method] carries an `@Scope` annotation, returns a `ScopeDesign.type('…')`
  /// expression to embed in the generated definition; `null` when absent.
  ///
  /// This is the method-level counterpart of [_scopeDesignExpression]: factory
  /// methods can declare their own scope, which overrides nothing here but is
  /// written into the factory-method pod definition.
  ///
  /// ### Parameters
  /// - [method]: the factory method to inspect.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// A `ScopeDesign.type('…')` expression, or `null` when the method has no
  /// usable scope annotation.
  ///
  /// ### See Also
  /// - [_scopeDesignExpression]
  /// - [_scopeDesignFromValues]
  /// {@endtemplate}
  String? _scopeDesignExpressionForMethod(MethodDeclaration method, Map<String, ClassDeclaration> classByName) {
    for (final annotation in method.getAnnotations()) {
      final name = annotation.getName();
      if (!matchesOrExtendsAnnotation(name, {_scopeName}, classByName)) continue;
      final values = annotation.getUserProvidedValues();
      return _scopeDesignFromValues(values);
    }

    return null;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_scope_design_from_values}
  /// Turns the user-provided values of a `@Scope` annotation into a
  /// `ScopeDesign.type('…')` expression.
  ///
  /// The annotation value is read from the named `value` key first and from
  /// the positional `$0` key second, because the analyzer exposes positional
  /// arguments under `$0`. The string is trimmed and lower-cased so
  /// `@Scope(' Singleton ')` produces the same design as `@Scope('singleton')`.
  ///
  /// ### Parameters
  /// - [values]: the annotation's user-provided values.
  ///
  /// ### Returns
  /// A `ScopeDesign.type('…')` expression, or `null` when the value is
  /// missing, not a string, or blank.
  ///
  /// ### See Also
  /// - [_scopeDesignExpression]
  /// - [_scopeDesignExpressionForMethod]
  /// {@endtemplate}
  String? _scopeDesignFromValues(Map<String, Object?> values) {
    final value = values['value'] ?? values[r'$0'];
    if (value is String && value.trim().isNotEmpty) {
      return "ScopeDesign.type('${value.trim().toLowerCase()}')";
    }

    return null;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_pod_annotation_value}
  /// Reads the first non-empty name from a naming annotation on [method].
  ///
  /// It scans the method's annotations, keeps those that are (or extend) one of
  /// [targets], and returns the first non-empty string found under `name`,
  /// `value` or the positional `$0` key. Returns `null` when nothing usable is
  /// found so callers can decide on their own fallback.
  ///
  /// ### Parameters
  /// - [method]: the factory method to inspect.
  /// - [targets]: the annotation names that may carry a pod name.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// The first non-empty name, or `null`.
  ///
  /// ### See Also
  /// - [_podMethodPreferredName]
  /// {@endtemplate}
  String? _podAnnotationValue(MethodDeclaration method, Set<String> targets, Map<String, ClassDeclaration> classByName) {
    for (final annotation in method.getAnnotations()) {
      final name = annotation.getName();
      if (!matchesOrExtendsAnnotation(name, targets, classByName)) continue;
      final values = annotation.getUserProvidedValues();
      final v = values['name'] ?? values['value'] ?? values[r'$0'];
      if (v is String && v.isNotEmpty) return v;
    }

    return null;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_pod_method_preferred_name}
  /// Computes the preferred pod name for a `@Pod`-annotated factory method.
  ///
  /// The policy matches the reflective pod-method naming:
  /// 1. `@Named('name')` wins outright
  /// 2. `@Pod('value')` wins when non-empty
  /// 3. the bare method name is used when no explicit name is given
  ///
  /// ### Parameters
  /// - [method]: the factory method.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// The resolved name. It is never empty because the method name is the last
  /// fallback.
  ///
  /// ### Notes
  /// See [_podAnnotationValue] for the value resolution order. Callers should
  /// treat a collision with an existing definition that is *not* this exact
  /// factory method as an error in the caller, not in this helper.
  /// {@endtemplate}
  String _podMethodPreferredName(MethodDeclaration method, Map<String, ClassDeclaration> classByName) {
    final named = _podAnnotationValue(method, {_namedName}, classByName);
    if (named != null) return named;
    final pod = _podAnnotationValue(method, {_podName}, classByName);
    if (pod != null) return pod;
    return method.getName();
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_build_pod_method_supplier}
  /// Builds the async supplier closure for a `@Pod` factory method.
  ///
  /// The generated closure first resolves the owning configuration pod, then
  /// calls the factory method with the resolved arguments:
  ///
  /// ```dart
  /// (PodFactory factory) async {
  ///   final configuration = await factory.get(Class<MyConfig>());
  ///   return configuration.myService(await factory.get(Class<Repo>()));
  /// }
  /// ```
  ///
  /// ### Parameters
  /// - [configuration]: the class declaring the factory method.
  /// - [method]: the `@Pod`-annotated method.
  /// - [configurationPrefix]: import prefix for the configuration class.
  /// - [classToPrefix]: simple-name to import-prefix map used when a
  ///   parameter's link URI has no usable prefix.
  /// - [podMethodByReturnType]: return-type to pod-name map used to resolve
  ///   parameters that have no direct class handle.
  /// - [libraryAliases]: library URI to import-prefix map.
  /// - [classByName]: index of known declarations.
  ///
  /// ### Returns
  /// The supplier source, or `null` when a required parameter cannot be
  /// resolved (the caller then skips the method).
  ///
  /// ### Behavior
  /// - Optional or nullable parameters are wrapped in `_optional(...)` so a
  ///   missing pod does not fail the whole supplier.
  /// - Optional parameters that cannot be resolved at all are dropped from
  ///   the call.
  ///
  /// ### See Also
  /// - [_buildParameterLookup]
  /// {@endtemplate}
  String? _buildPodMethodSupplier(
    ClassDeclaration configuration,
    MethodDeclaration method,
    String configurationPrefix,
    Map<String, String> classToPrefix,
    Map<String, String> podMethodByReturnType,
    Map<String, String> libraryAliases,
    Map<String, ClassDeclaration> classByName,
  ) {
    final positionalArgs = <String>[];
    final namedArgs = <String>[];

    for (final parameter in method.getParameters()) {
      final parameterType = parameter.getLinkDeclaration().getName();

      // Fast path: a registered library prefix for the parameter's written
      // type reference, resolved from the URI the parameter was declared with.
      final referencePrefix = _typeReferencePrefix(parameter.getLinkDeclaration(), libraryAliases);

      // Fall back to the simple-name prefix map for parameters whose link
      // URI carries no useful import prefix.
      final typePrefix = classToPrefix.containsKey(parameterType) && !isPrimitiveType(parameterType)
        ? classToPrefix[parameterType]
        : null;

      var lookup = _buildParameterLookup(
        parameter: parameter,
        referencePrefix: referencePrefix,
        typePrefix: typePrefix,
        parameterType: parameterType,
        podMethodByReturnType: podMethodByReturnType,
        classByName: classByName,
      );

      if (lookup != null && (!parameter.getIsRequired() || parameter.getIsNullable())) {
        lookup = "_optional(factory, () async => $lookup)";
      }

      if (lookup == null) {
        if (parameter.getIsRequired()) return null;
        continue;
      }

      final argument = 'await $lookup';
      if (parameter.getIsNamed()) {
        namedArgs.add('${parameter.getName()}: $argument');
      } else {
        positionalArgs.add(argument);
      }
    }

    final arguments = [...positionalArgs, ...namedArgs];
    final configurationName = configuration.getName();
    final buffer = StringBuffer('(PodFactory factory) async {\n');
    buffer.writeln('  final configuration = await factory.get(Class<$configurationPrefix$configurationName>());');
    buffer.writeln('  return configuration.${method.getName()}(');
    for (final argument in arguments) {
      buffer.writeln('    $argument,');
    }
    buffer.writeln('  );');
    buffer.write('}');
    return buffer.toString();
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_type_reference_prefix}
  /// Resolves the imported library prefix (e.g. `"p3."`) for a written type
  /// reference.
  ///
  /// [link] is the raw type reference the writer sees on parameters or
  /// return types. It may carry either a `referenceUri` (the import where the
  /// type was found) or a `canonicalUri` (where the type is declared). Both
  /// point at a library file, and that file URI is the same key used by
  /// [libraryAliases] to map libraries to generated import prefixes.
  ///
  /// Any fragment is stripped because [LinkDeclaration] URIs routinely include
  /// one (e.g. `package:example/logger.dart#Logger`).
  ///
  /// ### Parameters
  /// - [link]: the type reference, or `null` when the declaration has none.
  /// - [libraryAliases]: library URI to import-prefix map.
  ///
  /// ### Returns
  /// The prefix including its trailing dot (e.g. `"p3."`), or `null` when the
  /// library is not part of the generated import set, so callers can fall back
  /// to the simple-name prefix map.
  /// {@endtemplate}
  String? _typeReferencePrefix(LinkDeclaration? link, Map<String, String> libraryAliases) {
    if (link == null) return null;

    final uri = link.getReferenceUri() ?? link.getCanonicalUri();
    final raw = uri?.toString();
    if (raw == null || raw.isEmpty) return null;

    final alias = libraryAliases[raw.split('#').first];
    return alias == null ? null : '$alias.';
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_value_expression}
  /// Extracts the literal expression of a `@Value` annotation on [parameter], if any.
  ///
  /// The expression is read from the positional `$0` key first, then `value`,
  /// then `expression`, because `@Value` can be written positionally or with
  /// either named argument. Any non-null value is stringified for embedding in
  /// generated code.
  ///
  /// ### Parameters
  /// - [parameter]: the constructor or factory-method parameter to inspect.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// The raw expression text (for example `'server.port'`), or `null` when
  /// the parameter has no `@Value` annotation or the annotation carries no
  /// value.
  ///
  /// ### See Also
  /// - [_buildParameterLookup]
  /// - [_castTarget]
  /// {@endtemplate}
  String? _valueExpression(ParameterDeclaration parameter, Map<String, ClassDeclaration> classByName) {
    for (final ann in parameter.getAnnotations()) {
      final annName = ann.getName();
      if (!matchesOrExtendsAnnotation(annName, {_valueName}, classByName)) continue;
      final Map<String, dynamic> values = ann.getUserProvidedValues();
      final Object? raw = values[r'$0'] ?? values['value'] ?? values['expression'];
      if (raw != null) return raw.toString();
    }
    return null;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_cast_target}
  /// Returns the written type name to cast to for `@Value`-bound parameters.
  ///
  /// `_resolveConfigValue` returns a dynamically typed value, so the generated
  /// code casts it to the parameter's written type when one is known. The cast
  /// is skipped for `dynamic`, `Object` and an empty type, where it would add
  /// nothing.
  ///
  /// ### Parameters
  /// - [parameterType]: the written type name of the parameter.
  /// - [referencePrefix]: import prefix for that type, or `null`.
  ///
  /// ### Returns
  /// - `null` for an empty type, `dynamic` or `Object`.
  /// - `referencePrefix + parameterType` for a non-primitive type with a
  ///   prefix.
  /// - `parameterType` otherwise.
  ///
  /// ### See Also
  /// - [_buildParameterLookup]
  /// {@endtemplate}
  String? _castTarget(String parameterType, String? referencePrefix) {
    if (parameterType.isEmpty || parameterType == 'dynamic' || parameterType == 'Object') {
      return null;
    }
    if (referencePrefix != null && !isPrimitiveType(parameterType)) {
      return '$referencePrefix$parameterType';
    }
    return parameterType;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_build_parameter_lookup}
  /// Builds the supplier lookup expression for an injectable parameter.
  ///
  /// The resolution is ordered from most to least specific:
  /// 1. A `@Value` annotation becomes a `_resolveConfigValue(...)` call, with a
  ///    cast to the written type when one is known.
  /// 2. A non-primitive type with an import prefix becomes
  ///    `factory.get(Class<prefixType>())`.
  /// 3. A type with a pointer-qualified name becomes
  ///    `factory.get(Class.fromQualifiedName('...'))`.
  /// 4. A return type produced by a known factory method becomes
  ///    `factory.getPod('name')`.
  /// 5. A type with a simple-name prefix becomes
  ///    `factory.get(Class<prefixType>())`.
  ///
  /// ### Parameters
  /// - [parameter]: the parameter being injected.
  /// - [referencePrefix]: import prefix resolved from the parameter's
  ///   library URI, or `null`.
  /// - [typePrefix]: fallback prefix from the simple-name map, or `null`.
  /// - [parameterType]: the written type name.
  /// - [podMethodByReturnType]: return-type to pod-name map.
  /// - [classByName]: index of known declarations.
  ///
  /// ### Returns
  /// A Dart expression that resolves the dependency, or `null` when no rule
  /// matched. A `null` result makes the caller drop an optional parameter or
  /// reject the whole supplier for a required one.
  ///
  /// ### See Also
  /// - [_valueExpression]
  /// - [_castTarget]
  /// - [_primitiveClassLiteral]
  /// {@endtemplate}
  String? _buildParameterLookup({
    required ParameterDeclaration parameter,
    required String? referencePrefix,
    required String? typePrefix,
    required String parameterType,
    required Map<String, String> podMethodByReturnType,
    required Map<String, ClassDeclaration> classByName,
  }) {
    final valueExpression = _valueExpression(parameter, classByName);
    if (valueExpression != null) {
      final castTarget = _castTarget(parameterType, referencePrefix);
      final targetType = _primitiveClassLiteral(parameterType) ?? "Class.fromQualifiedName('${parameter.getLinkDeclaration().getPointerQualifiedName()}')";
      return "_resolveConfigValue(factory, ${_dartStringLiteral(valueExpression)}, $targetType)${castTarget == null ? '' : ' as $castTarget'}";
    }

    if (referencePrefix != null && !isPrimitiveType(parameterType)) {
      return 'factory.get(Class<$referencePrefix$parameterType>())';
    }

    final q = parameter.getLinkDeclaration().getPointerQualifiedName();
    if (q.isNotEmpty) {
      return "factory.get(Class.fromQualifiedName('$q'))";
    }

    if (podMethodByReturnType.containsKey(parameterType)) {
      return "factory.getPod('${podMethodByReturnType[parameterType]}')";
    }

    if (typePrefix != null) {
      return 'factory.get(Class<$typePrefix$parameterType>())';
    }

    return null;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_profile_condition}
  /// Reads a `@Profile` annotation from [component], if present.
  ///
  /// Profile-scoped pods must only be registered when their profiles are
  /// active, so [write] wraps their generated registration in a
  /// `_matchesProfile` check built from this result.
  ///
  /// ### Parameters
  /// - [component]: the class declaration to inspect.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// A record with the profile names and the `negate` flag, or `null` when the
  /// component is not profile-scoped. The first non-empty `@Profile` wins.
  ///
  /// ### Behavior
  /// Profiles are read from `profiles`, `value` or the positional `$0` key. A
  /// list value is mapped to strings, skipping `null` entries; a scalar value
  /// yields an empty list and is therefore ignored. `negate` is `true` when the
  /// annotation value is `true`, when the annotation was constructed through
  /// the `Profile.not(...)` named constructor, or when the resolved annotation
  /// text contains `negate: true`.
  /// {@endtemplate}
  ({List<String> profiles, bool negate})? _profileCondition(
    ClassDeclaration component,
    Map<String, ClassDeclaration> classByName,
  ) {
    for (final annotation in component.getAnnotations()) {
      if (!matchesOrExtendsAnnotation(
        annotation.getName(),
        const {'Profile'},
        classByName,
      )) {
        continue;
      }

      final values = annotation.getUserProvidedValues();
      final raw = values['profiles'] ?? values['value'] ?? values[r'$0'];
      final profiles = raw is List
          ? [
              for (final entry in raw)
                if (entry != null) entry.toString(),
            ]
          : const <String>[];

      if (profiles.isEmpty) continue;

      final annotationSource = annotation.toString();
      final isNegated = values['negate'] == true ||
          annotationSource.contains('.not(') ||
          annotationSource.contains('negate: true') ||
          annotationSource.contains('negate = true');
      return (profiles: profiles, negate: isNegated);
    }
    return null;
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_profile_list}
  /// Renders [profiles] as an escaped Dart string list.
  ///
  /// Each profile is escaped with `escapeDartStringLiteral` and wrapped in
  /// single quotes, then joined with `, ` inside square brackets. The result is
  /// embedded directly in the generated `_matchesProfile` call.
  ///
  /// ### Parameters
  /// - [profiles]: the profile names to render.
  ///
  /// ### Returns
  /// A literal such as `['dev', 'local']`, or `[]` for an empty list.
  ///
  /// ### See Also
  /// - [_profileCondition]
  /// {@endtemplate}
  String _profileList(List<String> profiles) =>
      '[${profiles.map((profile) => "'${escapeDartStringLiteral(profile)}'").join(', ')}]';

  /// {@template jetleaf_tools_aot_pod_registry_writer_resolve_pod_name}
  /// Resolves the explicit or default pod name for [component].
  ///
  /// Inspects `@Named('customName')` or `@Component('customName')` / `@Service('customName')`
  /// values. If omitted, falls back to the camel-cased class identifier (e.g. `UserRepository` -> `userRepository`).
  ///
  /// ### Parameters
  /// - [component]: the class declaration being registered.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// A non-empty name: the explicit annotation value when one is present,
  /// otherwise `camelCase(component.getName())`.
  ///
  /// ### Behavior
  /// `@Named` is authoritative and overwrites any earlier name. Other
  /// stereotype annotations (`@Component`, `@Service`, `@Repository`,
  /// `@Controller`, `@RestController`, `@Configuration`, `@Pod`) only fill the
  /// name when it is still unset (`??=`), so `@Named` wins regardless of
  /// annotation order. Values are read from `name`, `value` or `$0` depending
  /// on the annotation.
  /// {@endtemplate}
  String _resolvePodName(ClassDeclaration component, Map<String, ClassDeclaration> classByName) {
    String? name;
    for (final ann in component.getAnnotations()) {
      final annName = ann.getName();
      final values = ann.getUserProvidedValues();
      if (annName == _namedName || matchesOrExtendsAnnotation(annName, {_namedName}, classByName)) {
        final v = values['name'] ?? values['value'] ?? values[r'$0'];
        if (v is String && v.isNotEmpty) {
          name = v;
        }
      } else if (matchesOrExtendsAnnotation(annName, {
        _componentName,
        _serviceName,
        _repositoryName,
        _controllerName,
        _restController,
        _configurationName,
        _podName,
      }, classByName)) {
        final v = values['value'] ?? values['name'] ?? values[r'$0'];
        if (v is String && v.isNotEmpty) {
          name ??= v;
        }
      }
    }

    return (name != null && name.isNotEmpty) ? name : camelCase(component.getName());
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_has_annotation}
  /// Checks if [component] carries any annotation within [targets],
  /// considering meta-annotations.
  ///
  /// A thin convenience wrapper over [matchesOrExtendsAnnotation] used to
  /// detect `@Lazy`, `@Primary` and similar markers on a component.
  ///
  /// ### Parameters
  /// - [component]: the class declaration to inspect.
  /// - [targets]: annotation names that count as a match.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// `true` when at least one annotation matches, `false` otherwise.
  /// {@endtemplate}
  bool _hasAnnotation(ClassDeclaration component, Set<String> targets, Map<String, ClassDeclaration> classByName) {
    return component.getAnnotations().any(
      (a) => matchesOrExtendsAnnotation(a.getName(), targets, classByName),
    );
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_build_instance_supplier}
  /// Synthesizes a static, strongly-typed asynchronous instance supplier lambda:
  ///
  /// ```dart
  /// (PodFactory factory) async => MyService(await factory.get(Class<Repo>()))
  /// ```
  ///
  /// Automatically resolves positional and named constructor arguments by
  /// inspecting parameter types and `@Named` qualifiers against the container.
  ///
  /// ### Parameters
  /// - [component]: the class to instantiate.
  /// - [prefix]: import prefix for the class, or an empty string.
  /// - [className]: the class's simple name.
  /// - [classToPrefix]: simple-name to import-prefix map.
  /// - [podMethodByReturnType]: return-type to pod-name map.
  /// - [libraryAliases]: library URI to import-prefix map.
  ///
  /// ### Returns
  /// The supplier source, or `null` when a constructor parameter cannot be
  /// resolved (the caller then skips the component).
  ///
  /// ### Behavior
  /// - The unnamed constructor is preferred; otherwise the first declared
  ///   constructor is used. With no constructor at all, a no-argument lambda is
  ///   generated.
  /// - When a parameter is typed `dynamic`, `Object` or has no type, the
  ///   matching field's type is used as a fallback.
  /// - A `@Named` qualifier takes precedence and resolves through
  ///   `factory.getPod('...')`; otherwise an import prefix, then a factory
  ///   method return type, is tried.
  /// - Non-required or nullable parameters are wrapped in `_optional(...)`.
  /// {@endtemplate}
  String? _buildInstanceSupplier(
    ClassDeclaration component,
    String prefix,
    String className,
    Map<String, String> classToPrefix,
    Map<String, String> podMethodByReturnType,
    Map<String, String> libraryAliases,
  ) {
    final constructors = component.getConstructors();
    ConstructorDeclaration? targetConstructor;

    if (constructors.isNotEmpty) {
      targetConstructor = constructors.firstWhere(
        (c) => c.getName().isEmpty,
        orElse: () => constructors.first,
      );
    }

    if (targetConstructor == null) {
      return '(PodFactory factory) async => $prefix$className()';
    }

    final positionalArgs = <String>[];
    final namedArgs = <String>[];

    for (final param in targetConstructor.getParameters()) {
      var paramTypeName = param.getLinkDeclaration().getName();
      if (paramTypeName.isEmpty || paramTypeName == 'dynamic' || paramTypeName == 'Object') {
        final field = component.getField(param.getName());
        final fieldTypeName = field?.getLinkDeclaration().getName();
        if (fieldTypeName != null && fieldTypeName.isNotEmpty && fieldTypeName != 'dynamic' && fieldTypeName != 'Object') {
          paramTypeName = fieldTypeName;
        }
      }

      String? namedQualifier;
      for (final ann in param.getAnnotations()) {
        if (ann.getName() == 'Named') {
          namedQualifier = ann.getUserProvidedValues()['value']?.toString() ?? ann.getUserProvidedValues()['name']?.toString();
        }
      }

      String lookup;
      final typePrefix = _typeReferencePrefix(param.getLinkDeclaration(), libraryAliases) ?? classToPrefix[paramTypeName];
      if (namedQualifier != null && namedQualifier.isNotEmpty) {
        lookup = "factory.getPod('$namedQualifier')";
      } else if (typePrefix != null && !isPrimitiveType(paramTypeName)) {
        lookup = "factory.get(Class<$typePrefix$paramTypeName>())";
      } else if (podMethodByReturnType.containsKey(paramTypeName)) {
        final podMethodName = podMethodByReturnType[paramTypeName]!;
        lookup = "factory.getPod('$podMethodName')";
      } else {
        return null;
      }

      if (!param.getIsRequired() || param.getIsNullable()) {
        lookup = "_optional(factory, () async => $lookup)";
      }

      if (param.getIsNamed()) {
        namedArgs.add('${param.getName()}: await $lookup');
      } else {
        positionalArgs.add('await $lookup');
      }
    }

    final argsList = [
      ...positionalArgs,
      ...namedArgs,
    ].join(', ');

    return '(PodFactory factory) async => $prefix$className($argsList)';
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_build_init_invoker}
  /// Synthesizes a static initialization closure for methods annotated with `@PostConstruct`.
  ///
  /// The invoker is attached to the generated pod definition as
  /// `initMethodInvoker`, so the container can run lifecycle initialization
  /// without reflection.
  ///
  /// ### Parameters
  /// - [component]: the class whose lifecycle methods are collected.
  /// - [prefix]: import prefix for the class; accepted for symmetry with the
  ///   supplier builders but does not affect the generated invoker.
  /// - [className]: the class's simple name; likewise unused by the invoker.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// `null` when no no-argument `@PostConstruct` method exists. Otherwise:
  /// - a synchronous-shaped closure returning the method's `Future` when it is
  ///   asynchronous, for a single method;
  /// - an `async` closure that awaits every future, when several methods are
  ///   annotated.
  ///
  /// ### Behavior
  /// Methods with parameters are ignored. The generated code calls each method
  /// dynamically and checks whether the result is a `Future` before awaiting
  /// it.
  ///
  /// ### See Also
  /// - [_buildDestroyInvoker]
  /// {@endtemplate}
  String? _buildInitInvoker(
    ClassDeclaration component,
    String prefix,
    String className,
    Map<String, ClassDeclaration> classByName,
  ) {
    final matchingMethods = <MethodDeclaration>[];
    for (final method in component.getMethods()) {
      if (method.getParameters().isNotEmpty) continue;
      for (final annotation in method.getAnnotations()) {
        if (matchesOrExtendsAnnotation(annotation.getName(), _postConstructNames, classByName)) {
          matchingMethods.add(method);
          break;
        }
      }
    }
    if (matchingMethods.isEmpty) return null;

    if (matchingMethods.length == 1) {
      final method = matchingMethods.single;
      final buffer = StringBuffer('(instance) {\n');
      buffer.writeln('  final result = (instance as dynamic).${method.getName()}();');
      buffer.writeln('  if (result is Future) {');
      buffer.writeln('    return result;');
      buffer.writeln('  }');
      buffer.write('}');
      return buffer.toString();
    }

    final buffer = StringBuffer('(instance) async {\n');
    for (final method in matchingMethods) {
      buffer.writeln('  final res_${method.getName()} = (instance as dynamic).${method.getName()}();');
      buffer.writeln('  if (res_${method.getName()} is Future) {');
      buffer.writeln('    await res_${method.getName()};');
      buffer.writeln('  }');
    }
    buffer.write('}');
    return buffer.toString();
  }

  /// {@template jetleaf_tools_aot_pod_registry_writer_build_destroy_invoker}
  /// Synthesizes a static disposal closure for methods annotated with `@PreDestroy`.
  ///
  /// The invoker is attached to the generated pod definition as
  /// `destroyMethodInvoker`, so the container can run lifecycle destruction
  /// without reflection.
  ///
  /// ### Parameters
  /// - [component]: the class whose lifecycle methods are collected.
  /// - [prefix]: import prefix for the class; accepted for symmetry with the
  ///   supplier builders but does not affect the generated invoker.
  /// - [className]: the class's simple name; likewise unused by the invoker.
  /// - [classByName]: index of known declarations used to resolve
  ///   meta-annotations.
  ///
  /// ### Returns
  /// `null` when no no-argument `@PreDestroy` method exists. Otherwise:
  /// - a synchronous-shaped closure returning the method's `Future` when it is
  ///   asynchronous, for a single method;
  /// - an `async` closure that awaits every future, when several methods are
  ///   annotated.
  ///
  /// ### Behavior
  /// Methods with parameters are ignored. The generated code calls each method
  /// dynamically and checks whether the result is a `Future` before awaiting
  /// it.
  ///
  /// ### See Also
  /// - [_buildInitInvoker]
  /// {@endtemplate}
  String? _buildDestroyInvoker(
    ClassDeclaration component,
    String prefix,
    String className,
    Map<String, ClassDeclaration> classByName,
  ) {
    final matchingMethods = <MethodDeclaration>[];
    for (final method in component.getMethods()) {
      if (method.getParameters().isNotEmpty) continue;
      for (final annotation in method.getAnnotations()) {
        if (matchesOrExtendsAnnotation(annotation.getName(), _preDestroyNames, classByName)) {
          matchingMethods.add(method);
          break;
        }
      }
    }
    if (matchingMethods.isEmpty) return null;

    if (matchingMethods.length == 1) {
      final method = matchingMethods.single;
      final buffer = StringBuffer('(instance) {\n');
      buffer.writeln('  final result = (instance as dynamic).${method.getName()}();');
      buffer.writeln('  if (result is Future) {');
      buffer.writeln('    return result;');
      buffer.writeln('  }');
      buffer.write('}');
      return buffer.toString();
    }

    final buffer = StringBuffer('(instance) async {\n');
    for (final method in matchingMethods) {
      buffer.writeln('  final res_${method.getName()} = (instance as dynamic).${method.getName()}();');
      buffer.writeln('  if (res_${method.getName()} is Future) {');
      buffer.writeln('    await res_${method.getName()};');
      buffer.writeln('  }');
    }
    buffer.write('}');
    return buffer.toString();
  }
}