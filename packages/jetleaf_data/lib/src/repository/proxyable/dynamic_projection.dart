// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import '../../exception/data_access_exception.dart';
import '../../mapping/entity_metadata.dart';

/// {@template jetleaf_dynamic_projection_exception}
/// A runtime projection could not be resolved or materialized.
///
/// Raised by [DynamicProjection] when the `Class` argument names an
/// unsupported projection (an interface the entity does not implement, an
/// enum, a function, or `dynamic`), when the projection class has no usable
/// constructor, or when a constructor parameter cannot be read from the
/// entity.
///
/// ### Handling
/// It is a programming error: pass a concrete DTO class whose constructor
/// parameter names match entity properties, or declare the projection
/// statically in the method's return type.
/// {@endtemplate}
class DynamicProjectionException extends DataAccessException {
  /// {@template jetleaf_dynamic_projection_exception_projection_type}
  /// Simple name of the projection that failed, when known.
  /// {@endtemplate}
  final String? projectionType;

  /// {@template jetleaf_dynamic_projection_exception_constructor}
  /// Creates a dynamic-projection exception.
  ///
  /// ### Parameters
  /// - [message]: what could not be projected.
  /// - [projectionType]: the projection type name, if known.
  /// - [cause]: the underlying error, if any.
  /// {@endtemplate}
  DynamicProjectionException(
    String message, {
    this.projectionType,
    Object? cause,
  }) : super(message, cause);

  /// {@template jetleaf_dynamic_projection_exception_get_projection_type}
  /// Returns the projection type name that failed, if known.
  /// {@endtemplate}
  String? getProjectionType() => projectionType;
}

/// {@template jetleaf_dynamic_projection}
/// A projection selected at runtime by a `Class<U>` or `Type` repository-method
/// parameter.
///
/// Static projections are part of a method's declared return type and are
/// mapped by generated code. A dynamic projection instead lets the caller
/// choose the result type per call:
///
/// ```dart
/// abstract interface class UserRepository extends JetleafRepository<User, String> {
///   Future<List<U>> findByActiveTrue<U>(Class<U> projection);
/// }
///
/// final rows = await users.findByActiveTrue(Class<UserSummary>());
/// ```
///
/// The proxy resolves the argument ([resolve]), strips it from the arguments
/// that bind the query ([withoutArgument]) and maps every entity of the result
/// to the chosen type ([project]).
///
/// ### Supported projection types
/// | Projection | Result |
/// | --- | --- |
/// | The entity type, a supertype, or an interface it implements | The entity itself. |
/// | A concrete class with a constructor | An instance whose arguments are read from entity properties by parameter name. |
///
/// ### Unsupported projection types
/// Interfaces and abstract classes the entity does not implement, enums,
/// functions, records, `dynamic` and `Object`-less types are rejected with a
/// [DynamicProjectionException]. Dart cannot synthesize an implementation of
/// an arbitrary interface at runtime, so an interface projection must either
/// be implemented by the entity or be declared statically.
///
/// `Page` and `Slice` results are also rejected: their element type is fixed
/// when the container is built, so an erased runtime projection cannot produce
/// a correctly typed page. Project a `List` and build the page from it, or
/// declare the projection statically.
///
/// ### See Also
/// - [DynamicProjectionException]
/// - `ProxyableRepository`
/// {@endtemplate}
final class DynamicProjection with EqualsAndHashCode {
  /// {@template jetleaf_dynamic_projection_class}
  /// Reflective [Class] handle for [DynamicProjection].
  ///
  /// It identifies the type in Jetleaf's materialized runtime registry, so
  /// `Class<DynamicProjection>()` comparisons and type lookups work without
  /// mirrors.
  /// {@endtemplate}
  static final Class<DynamicProjection> CLASS = Class<DynamicProjection>(null, PackageNames.DATA);

  /// {@template jetleaf_dynamic_projection_parameter_index}
  /// Position of the projection argument in the method's declaration order.
  ///
  /// [withoutArgument] uses it to remove exactly that entry before the query
  /// binder consumes the remaining values.
  /// {@endtemplate}
  final int _parameterIndex;

  /// {@template jetleaf_dynamic_projection_parameter_name}
  /// Name of the projection parameter, used in diagnostics.
  /// {@endtemplate}
  final String _parameterName;

  /// {@template jetleaf_dynamic_projection_projection_type}
  /// The runtime class selected by the caller.
  /// {@endtemplate}
  final Class<dynamic> _projectionType;

  const DynamicProjection._({
    required int parameterIndex,
    required String parameterName,
    required Class<dynamic> projectionType,
  })  : _parameterIndex = parameterIndex,
        _parameterName = parameterName,
        _projectionType = projectionType;

  /// {@template jetleaf_dynamic_projection_has_parameter}
  /// Whether [method] declares a parameter that can select a projection.
  ///
  /// A parameter qualifies when its type is `Class` or `Type`. The check is
  /// purely structural, so it can run before arguments are normalized.
  ///
  /// ### Parameters
  /// - [method]: the repository method to inspect.
  ///
  /// ### Returns
  /// `true` when at least one parameter is typed `Class` or `Type`.
  /// {@endtemplate}
  static bool hasProjectionParameter(Method method) {
    for (final parameter in method.getParameters()) {
      if (_isProjectionParameter(parameter)) return true;
    }
    return false;
  }

  /// {@template jetleaf_dynamic_projection_resolve}
  /// Resolves the projection selected by [method]'s `Class` or `Type`
  /// parameter.
  ///
  /// ### Parameters
  /// - [method]: the repository method.
  /// - [orderedArguments]: its arguments in declaration order, as produced by
  ///   `ParameterBinder.normalizeArguments`.
  ///
  /// ### Returns
  /// The resolved projection, or `null` when the method has no projection
  /// parameter.
  ///
  /// ### Throws
  /// - [DynamicProjectionException] when more than one projection parameter is
  ///   declared, when the argument is missing or is neither a `Class` nor a
  ///   `Type`, when a `Type` cannot be resolved, or when the type is
  ///   `dynamic`.
  /// {@endtemplate}
  static DynamicProjection? resolve(Method method, List<Object?> orderedArguments) {
    final parameters = method.getParameters().toList();
    int? index;
    String? name;

    for (var i = 0; i < parameters.length; i++) {
      final parameter = parameters[i];
      if (!_isProjectionParameter(parameter)) continue;
      if (index != null) {
        throw DynamicProjectionException(
          'Method ${method.getName()} declares more than one projection '
          'parameter ($name and ${parameter.getName()}); a dynamic projection '
          'must be selected by exactly one.',
          projectionType: parameter.getReturnClass().getSimpleName(),
        );
      }
      index = i;
      name = parameter.getName();
    }

    if (index == null) return null;

    if (index >= orderedArguments.length || orderedArguments[index] == null) {
      throw DynamicProjectionException(
        'Projection parameter "$name" of ${method.getName()} received no '
        'Class or Type argument.',
      );
    }

    final argument = orderedArguments[index];
    final Class<dynamic> selection;
    if (argument is Class) {
      selection = argument;
    } else if (argument is Type) {
      try {
        selection = Class.forType<dynamic>(argument);
      } on Object catch (error) {
        throw DynamicProjectionException(
          'Projection Type $argument of ${method.getName()} is not registered '
          'at runtime: $error',
          cause: error,
        );
      }
    } else {
      throw DynamicProjectionException(
        'Projection parameter "$name" of ${method.getName()} must be a Class '
        'or a Type, got ${argument.runtimeType}.',
      );
    }

    final simpleName = selection.getSimpleName();
    if (simpleName == 'dynamic' || simpleName.isEmpty) {
      throw DynamicProjectionException(
        'Projection parameter "$name" of ${method.getName()} must carry a '
        'concrete type, got $simpleName.',
        projectionType: simpleName,
      );
    }

    return DynamicProjection._(
      parameterIndex: index,
      parameterName: name!,
      projectionType: selection,
    );
  }

  /// {@template jetleaf_dynamic_projection_get_parameter_index}
  /// Returns the position of the projection argument.
  /// {@endtemplate}
  int getParameterIndex() => _parameterIndex;

  /// {@template jetleaf_dynamic_projection_get_parameter_name}
  /// Returns the name of the projection parameter.
  /// {@endtemplate}
  String getParameterName() => _parameterName;

  /// {@template jetleaf_dynamic_projection_get_projection_type}
  /// Returns the runtime class selected by the caller.
  /// {@endtemplate}
  Class<dynamic> getProjectionType() => _projectionType;

  /// {@template jetleaf_dynamic_projection_without_argument}
  /// Returns [orderedArguments] without the projection entry.
  ///
  /// The projection selects a result type; it is not a query value, so it must
  /// not be consumed by the predicate binder. Other arguments keep their
  /// relative order.
  ///
  /// ### Parameters
  /// - [orderedArguments]: arguments in declaration order.
  ///
  /// ### Returns
  /// A new list with the entry at [getParameterIndex] removed, or the same
  /// contents when the index is out of range.
  /// {@endtemplate}
  List<Object?> withoutArgument(List<Object?> orderedArguments) {
    if (_parameterIndex >= orderedArguments.length) return orderedArguments;
    return [
      ...orderedArguments.take(_parameterIndex),
      ...orderedArguments.skip(_parameterIndex + 1),
    ];
  }

  /// {@template jetleaf_dynamic_projection_project}
  /// Maps one entity to the selected projection.
  ///
  /// ### Parameters
  /// - [entity]: the mapped entity instance.
  /// - [metadata]: metadata of the entity, used to read property values.
  ///
  /// ### Returns
  /// - [entity] itself when the projection type accepts it (the entity type,
  ///   a supertype, or an implemented interface);
  /// - a new projection instance otherwise, built from the unnamed
  ///   constructor with arguments matched to entity property names.
  ///
  /// ### Throws
  /// - [DynamicProjectionException] when the projection is an interface the
  ///   entity does not implement, is not instantiable, has no unnamed
  ///   constructor, or names a constructor parameter that the entity does not
  ///   expose.
  /// {@endtemplate}
  dynamic project(Object entity, EntityMetadata<dynamic> metadata) {
    final entityClass = metadata.getEntityClass();
    if (_projectionType.isAssignableFrom(entityClass)) {
      return entity;
    }

    final projectionName = _projectionType.getSimpleName();
    final isInterface = _projectionType.getClassDeclaration().getIsAbstract();
    if (isInterface) {
      throw DynamicProjectionException(
        'Cannot project ${metadata.getSimpleName()} to interface '
        '$projectionName at runtime: the entity does not implement it. '
        'Declare the projection statically or use a concrete DTO.',
        projectionType: projectionName,
      );
    }

    final constructor = _projectionType.getDefaultConstructor();
    if (constructor == null) {
      throw DynamicProjectionException(
        'Projection $projectionName has no unnamed constructor to build from '
        '${metadata.getSimpleName()}.',
        projectionType: projectionName,
      );
    }

    final named = <String, dynamic>{};
    final positional = <dynamic>[];
    for (final parameter in constructor.getParameters()) {
      final value = _readProperty(entity, parameter.getName(), metadata);
      if (parameter.isNamed()) {
        named[parameter.getName()] = value;
      } else {
        positional.add(value);
      }
    }

    try {
      return constructor.newInstance<dynamic>(
        named.isEmpty ? null : named,
        positional,
      );
    } on Object catch (error) {
      throw DynamicProjectionException(
        'Failed to build projection $projectionName from '
        '${metadata.getSimpleName()}: $error',
        projectionType: projectionName,
        cause: error,
      );
    }
  }

  /// Reads the entity property [property] for a projection constructor.
  ///
  /// Mapped columns are read through [EntityMetadata.readAttribute], which
  /// understands embedded paths. Relationships and plain getters fall back to
  /// the entity class's reflective field or method. Anything else is an error
  /// rather than a silently null value.
  Object? _readProperty(Object entity, String property, EntityMetadata<dynamic> metadata) {
    if (metadata.getColumnByProperty(property) != null) {
      try {
        return metadata.readAttribute(entity, property);
      } on Object {
        // Fall through to reflection: the column may be mapped without a
        // field handle in a hand-built metadata.
      }
    }

    final entityClass = metadata.getEntityClass();
    final field = entityClass.getField(property);
    if (field != null) return field.getValue(entity);

    final method = entityClass.getMethod(property);
    if (method != null) return method.invoke(entity);

    throw DynamicProjectionException(
      'Projection parameter "$property" does not match an entity property of '
      '${metadata.getSimpleName()}.',
      projectionType: _projectionType.getSimpleName(),
    );
  }

  /// Whether [parameter] is typed `Class` or `Type`.
  static bool _isProjectionParameter(Parameter parameter) {
    final type = parameter.getReturnClass();
    final name = type.getSimpleName();
    final qualified = type.getName();
    return name == 'Class' ||
        qualified == 'Class' ||
        name == 'Type' ||
        qualified == 'Type';
  }

  @override
  List<Object?> equalizedProperties() => [_parameterIndex, _parameterName, _projectionType];
}
