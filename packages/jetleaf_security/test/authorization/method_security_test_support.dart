import 'package:jetleaf_core/intercept.dart';
import 'package:jetleaf_core/lang.dart';

/// Dummy runtime types used as reflection keys for synthetic declarations.
class SyntheticOwnerA {}

class SyntheticOwnerB {}

class SyntheticOwnerC {}

class SyntheticOwnerD {}

class SyntheticOwnerE {}

class SyntheticOwnerF {}

/// Domain used for every synthetic reflection object in the tests.
final ProtectionDomain syntheticDomain = ProtectionDomain.system();

/// Library URI shared by synthetic declarations.
const String syntheticLibraryUri = 'package:jetleaf_security/test/synthetic.dart';

/// Library stub shared by synthetic declarations.
final LibraryDeclaration syntheticLibrary =
    StandardLibraryDeclaration.fromUri(syntheticLibraryUri);

/// A minimal annotation type used to prove meta-annotation lookup.
final class AdminOnly extends ReflectableAnnotation with EqualsAndHashCode {
  const AdminOnly();

  @override
  Type get annotationType => AdminOnly;

  @override
  List<Object?> equalizedProperties() => [runtimeType];
}

/// Builds a link declaration for [type] named [name].
///
/// The pointer qualified name matches the qualified name [registerSyntheticClass]
/// gives the declaration of [type], so hierarchy lookups resolve the synthetic
/// declaration instead of the one the generated test registry registered for
/// the same Dart type.
StandardLinkDeclaration syntheticLink(String name, Type type) =>
    StandardLinkDeclaration(
      name: name,
      type: type,
      pointerType: type,
      qualifiedName: '$syntheticLibraryUri.$name',
      isPublic: true,
      isSynthetic: false,
    );

/// Wraps a live annotation instance in declaration metadata.
StandardAnnotationDeclaration syntheticAnnotation(
  ReflectableAnnotation instance,
) {
  final type = instance.annotationType;
  final name = type.toString();
  return StandardAnnotationDeclaration(
    linkDeclaration: syntheticLink(name, type),
    instance: instance,
    isPublic: true,
    isSynthetic: false,
    name: name,
    type: type,
    fields: const {},
    userProvidedValues: const {},
  );
}

/// Builds a parameter declaration, optionally annotated.
StandardParameterDeclaration syntheticParameter(
  String name,
  Type type, {
  int index = 0,
  bool isNamed = false,
  bool isOptional = false,
  bool hasDefaultValue = false,
  Object? defaultValue,
  List<ReflectableAnnotation> annotations = const [],
}) => StandardParameterDeclaration(
  name: name,
  type: type,
  typeDeclaration: syntheticLink(name, type),
  isPublic: true,
  isSynthetic: false,
  index: index,
  isNamed: isNamed,
  isOptional: isOptional,
  isRequired: !isNamed && !isOptional,
  hasDefaultValue: hasDefaultValue,
  defaultValue: defaultValue,
  annotations: annotations.map(syntheticAnnotation).toList(growable: false),
);

/// Registers a class declaration for [T] and returns its reflective handle.
///
/// The declaration is registered under the qualified name
/// `<syntheticLibraryUri>.<name>` and the returned handle is built from that
/// declaration directly. The generated test registry also registers a
/// declaration for every type declared in the test sources, so resolving
/// `Class<T>()` would be ambiguous; returning a declared handle keeps the
/// synthetic metadata authoritative for the tests that use it.
Class<T> registerSyntheticClass<T>({
  List<ReflectableAnnotation> annotations = const [],
  List<MethodDeclaration> methods = const [],
  LinkDeclaration? superClass,
  List<LinkDeclaration> interfaces = const [],
}) {
  final name = '$T';
  final declaration = StandardClassDeclaration(
    name: name,
    type: T,
    library: syntheticLibrary,
    qualifiedName: '$syntheticLibraryUri.$name',
    isPublic: true,
    isSynthetic: false,
    annotations: annotations.map(syntheticAnnotation).toList(growable: false),
    methods: methods,
    superClass: superClass,
    interfaces: interfaces,
  );
  Runtime.registerType<T>(name, T, '$syntheticLibraryUri.$name');
  Runtime.registerClassDeclaration(declaration);
  return Class<T>.declared(declaration, syntheticDomain);
}

/// Registers a method for [T] and returns it as a reflective [Method].
///
/// The declaring class is registered with [classAnnotations], so class-level
/// precedence can be exercised together with method-level attributes.
Method registerSyntheticMethod<T>({
  required String name,
  List<ReflectableAnnotation> methodAnnotations = const [],
  List<ReflectableAnnotation> classAnnotations = const [],
  List<StandardParameterDeclaration> parameters = const [],
  LinkDeclaration? superClass,
  List<LinkDeclaration> interfaces = const [],
}) {
  final declaration = StandardMethodDeclaration(
    name: name,
    isPublic: true,
    isSynthetic: false,
    type: MethodDeclaration,
    returnType: syntheticLink('Object', Object),
    parameters: parameters,
    annotations: methodAnnotations.map(syntheticAnnotation).toList(growable: false),
  );
  final owner = registerSyntheticClass<T>(
    annotations: classAnnotations,
    methods: [declaration],
    superClass: superClass,
    interfaces: interfaces,
  );
  return Method.declared(declaration, syntheticDomain, owner.getClassDeclaration());
}

/// A [MethodInvocation] driven directly by tests.
final class FakeMethodInvocation<T> implements MethodInvocation<T> {
  final Method method;
  final Object target;
  final ExecutableArgument? arguments;
  final T Function() body;

  bool _invoked = false;
  T? _result;

  FakeMethodInvocation({
    required this.method,
    required this.body,
    this.target = const Object(),
    this.arguments,
  });

  @override
  ExecutableArgument? getArgument() => arguments;

  @override
  Method getMethod() => method;

  @override
  Object getTarget() => target;

  @override
  Class getTargetClass() => Class<Object>();

  @override
  bool isInvoked() => _invoked;

  @override
  Future<T> proceed([bool retry = false]) async {
    if (_invoked && !retry) return _result as T;
    _invoked = true;
    final result = body();
    _result = result;
    return result;
  }

  @override
  Future<void> hijack(T value) async {
    _invoked = true;
    _result = value;
  }

  /// The value stored by [proceed] or [hijack].
  T? obtainResult() => _result;

  @override
  Future<void> flush() async {
    _invoked = false;
    _result = null;
  }
}
