import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_type_ref_kind}
/// Semantic kind of a type captured by [TypeRef].
///
/// The kind lets consumers decide how to render or validate a type without
/// depending on analyzer-only classes such as [InterfaceType] or
/// [TypeParameterType].
/// {@endtemplate}
enum TypeRefKind {
  /// A class or interface type, carrying its type arguments.
  interfaceType,

  /// An unresolved type parameter, for example `T` in `Repository<T, ID>`.
  ///
  /// A repository contract whose entity or identifier type is this kind cannot
  /// be generated until the parameter is substituted with a concrete type.
  typeParameter,

  /// A function type such as `void Function(int)`.
  function,

  /// A record type such as `(int, String)`.
  record,

  /// The `dynamic` type.
  dynamicType,

  /// The `void` type.
  voidType,

  /// The `Never` type.
  neverType,

  /// Anything the model does not classify.
  unknown,
}

/// {@template jetleaf_tools_type_ref}
/// A stable, analyzer-independent description of a resolved Dart type.
///
/// The generator records these instead of raw analyzer elements so contract
/// models can be compared, cached and tested without holding an analysis
/// session alive. Interface types keep their name, owning library and
/// instantiated arguments; nullability is preserved for every kind that can
/// express it.
///
/// Equality and `hashCode` are provided by [EqualsAndHashCode] over
/// [equalizedProperties], and [displayName] is the canonical rendering.
/// {@endtemplate}
final class TypeRef with EqualsAndHashCode {
  /// The simple type name for interface types, or the full display string for
  /// function, record and unknown types.
  final String name;

  /// Canonical URI of the library declaring an interface type.
  ///
  /// `null` for non-interface kinds, or when the type was not resolved.
  final String? libraryUri;

  /// Instantiated type arguments, in declaration order.
  final List<TypeRef> arguments;

  /// Whether the type is nullable (`?` suffix).
  final bool isNullable;

  /// The semantic kind of the type.
  final TypeRefKind kind;

  /// {@macro jetleaf_tools_type_ref}
  const TypeRef({
    required this.name,
    required this.kind,
    this.libraryUri,
    this.arguments = const [],
    this.isNullable = false,
  });

  /// Converts an analyzer [type] into a stable reference.
  ///
  /// Interface types are decomposed into name, library and arguments.
  /// Type parameters are preserved as [TypeRefKind.typeParameter] so callers can
  /// reject unresolved contracts. Function, record and special types keep their
  /// analyzer display string because their structure is not needed by the
  /// repository model.
  factory TypeRef.fromDartType(DartType type) {
    final isNullable = type.nullabilitySuffix == NullabilitySuffix.question;

    if (type is InterfaceType) {
      return TypeRef(
        kind: TypeRefKind.interfaceType,
        name: type.element.name ?? type.getDisplayString(),
        libraryUri: type.element.library.uri.toString(),
        arguments: [
          for (final argument in type.typeArguments) ...[
            TypeRef.fromDartType(argument)
          ],
        ],
        isNullable: isNullable,
      );
    }

    if (type is TypeParameterType) {
      return TypeRef(
        kind: TypeRefKind.typeParameter,
        name: type.element.name ?? type.getDisplayString(),
        isNullable: isNullable,
      );
    }

    if (type is FunctionType) {
      return TypeRef(
        kind: TypeRefKind.function,
        name: type.getDisplayString(),
      );
    }

    if (type is RecordType) {
      return TypeRef(
        kind: TypeRefKind.record,
        name: type.getDisplayString(),
      );
    }

    if (type is DynamicType) {
      return const TypeRef(kind: TypeRefKind.dynamicType, name: 'dynamic');
    }

    if (type is VoidType) {
      return const TypeRef(kind: TypeRefKind.voidType, name: 'void');
    }

    if (type is NeverType) {
      return TypeRef(
        kind: TypeRefKind.neverType,
        name: 'Never',
        isNullable: isNullable,
      );
    }

    return TypeRef(
      kind: TypeRefKind.unknown,
      name: type.getDisplayString(),
    );
  }

  /// Whether this type or any of its arguments is an unresolved type
  /// parameter.
  ///
  /// Used to reject contracts whose generics were never specialized.
  bool get containsTypeParameter => kind == TypeRefKind.typeParameter || arguments.any((argument) => argument.containsTypeParameter);

  /// Human-readable rendering, for example `List<User?>`.
  ///
  /// The nullability suffix is appended for kinds that carry it in [name];
  /// function and record names already include their full display string.
  String get displayName {
    final buffer = StringBuffer(name);
    if (arguments.isNotEmpty) {
      buffer.write('<');
      buffer.write(arguments.map((argument) => argument.displayName).join(', '));
      buffer.write('>');
    }

    if (isNullable && kind != TypeRefKind.function && kind != TypeRefKind.record) {
      buffer.write('?');
    }
    return buffer.toString();
  }

  /// {@macro jetleaf_tools_type_ref}
  @override
  List<Object?> equalizedProperties() => [
    name,
    libraryUri,
    isNullable,
    kind,
    arguments,
  ];
}