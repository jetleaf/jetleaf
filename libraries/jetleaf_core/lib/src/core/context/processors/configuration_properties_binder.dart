import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_core/pod.dart';

import '../../annotations/configuration.dart';
import '../../aware.dart';

/// {@template configuration_properties_binder}
/// Binds values from the [Environment] into objects annotated with
/// [`@ConfigurationProperty`].
///
/// The binder is the reusable engine behind configuration binding. It is
/// registered as an infrastructure pod, so a `@Pod` factory method that
/// constructs an object itself can request it as a parameter and call [bind]
/// (for an existing instance) or [create] (when the object must be built
/// through a constructor):
///
/// ```dart
/// // A @ConfigurationProperty class is normally registered directly and
/// // bound by ConfigurationPropertyPodProcessor:
/// @Pod()
/// MigrationProperties migrationProperties() => MigrationProperties();
///
/// // Use the binder directly when code must construct the object itself:
/// final bound = binder.bind(MigrationProperties(), MigrationProperties.CLASS);
/// ```
///
/// Binding follows the same rules for both entry points:
/// - the prefix comes from the annotation, or from an explicit [bind]/[create]
///   argument;
/// - keys are matched exactly, then in kebab-case, then in snake_case;
/// - each value is converted to the field or parameter type with the pod
///   factory's conversion service;
/// - nested objects are created recursively when their type is not a
///   primitive, enum or collection;
/// - a missing value is ignored when `ignoreUnknownFields` is true, logged,
///   or rejected when `validate` is true.
///
/// ### Contract and invariants
/// - [bind] only writes fields the reflection layer reports as writable, so a
///   `final` field must be supplied through a constructor ([create]).
/// - [create] returns `null` when no constructor can be satisfied from the
///   resolved values, leaving the pod factory's normal dependency injection in
///   charge.
/// - The binder needs an [Environment] and a [ConfigurableListablePodFactory]
///   before use; the container supplies both through the aware callbacks.
///
/// ### See Also
/// - [ConfigurationProperty]
/// - `ConfigurationPropertyPodProcessor`
/// {@endtemplate}
class ConfigurationPropertiesBinder implements EnvironmentAware, PodFactoryAware {
  /// Logger used for binding diagnostics.
  final Log _logger = LogFactory.getLog(ConfigurationPropertiesBinder);

  /// The environment values are read from.
  Environment? _environment;

  /// The pod factory that owns the conversion service.
  ConfigurableListablePodFactory? _podFactory;

  /// {@macro configuration_properties_binder}
  ConfigurationPropertiesBinder();

  @override
  void setEnvironment(Environment environment) {
    _environment = environment;
  }

  @override
  void setPodFactory(PodFactory podFactory) {
    if (podFactory is ConfigurableListablePodFactory) {
      _podFactory = podFactory;
    }
  }

  /// The active environment, or an [IllegalStateException] when the container
  /// has not supplied one yet.
  Environment get _resolvedEnvironment => _environment ?? (throw IllegalStateException(
    'ConfigurationPropertiesBinder has no Environment. '
    'It must be created by the pod factory so the aware callback runs.',
  ));

  /// The active conversion service, or an [IllegalStateException] when the pod
  /// factory is missing.
  ConversionService get _conversionService => _podFactory?.getConversionService() ?? (throw IllegalStateException(
    'ConfigurationPropertiesBinder has no ConfigurableListablePodFactory. '
    'It must be created by the pod factory so the aware callback runs.',
  ));

  /// Binds environment values onto [target] and returns it.
  ///
  /// Only writable fields are populated; `final` fields keep the value the
  /// constructor gave them and should be bound with [create] instead.
  ///
  /// ### Parameters
  /// - [target]: the instance to write into.
  /// - [type]: the class metadata used to enumerate fields and read the
  ///   annotation. Pass the declared type, not `Object`.
  /// - [prefix]: overrides the annotation prefix.
  /// - [ignoreUnknownFields]: overrides the annotation flag.
  /// - [validate]: overrides the annotation flag. When true, a missing or
  ///   unconvertible value throws instead of being skipped.
  ///
  /// ### Returns
  /// The same [target] instance, after population.
  ///
  /// ### Throws
  /// [IllegalStateException] when validation is on and a value is missing or
  /// cannot be converted.
  Future<T> bind<T extends Object>(T target, Class type, {
    String? prefix,
    bool? ignoreUnknownFields,
    bool? validate,
  }) async {
    final annotation = type.getDirectAnnotation<ConfigurationProperty>();
    final activePrefix = prefix ?? annotation?.prefix ?? '';
    final activeIgnoreUnknown = ignoreUnknownFields ?? annotation?.ignoreUnknownFields ?? true;
    final activeValidate = validate ?? annotation?.validate ?? false;

    final values = await _resolveValues(type, activePrefix, activeIgnoreUnknown, activeValidate);
    _populateFields(target, type, values);
    return target;
  }

  /// Constructs a new instance of [type] with bound environment values.
  ///
  /// Constructor parameters are matched to fields by name (the usual
  /// `this.field` pattern), so `final` fields are supported. Optional named
  /// parameters without a value are omitted and keep their default; optional
  /// positional parameters are only supplied while values remain.
  ///
  /// ### Parameters
  /// - [type]: the class to build.
  /// - [prefix]: overrides the annotation prefix.
  /// - [ignoreUnknownFields]: overrides the annotation flag.
  /// - [validate]: overrides the annotation flag.
  ///
  /// ### Returns
  /// The bound instance, or `null` when no parameterized constructor can be
  /// satisfied from the resolved values (the pod factory should then construct
  /// the pod through dependency injection and call [bind] afterwards).
  ///
  /// ### Throws
  /// [IllegalStateException] when validation is on and a value is missing or
  /// cannot be converted.
  Future<T?> create<T>(Class<T> type, {
    String? prefix,
    bool? ignoreUnknownFields,
    bool? validate,
  }) async {
    final annotation = type.getDirectAnnotation<ConfigurationProperty>();
    final activePrefix = prefix ?? annotation?.prefix ?? '';
    final activeIgnoreUnknown = ignoreUnknownFields ?? annotation?.ignoreUnknownFields ?? true;
    final activeValidate = validate ?? annotation?.validate ?? false;

    final values = await _resolveValues(type, activePrefix, activeIgnoreUnknown, activeValidate);
    final ctor = _selectConstructor(type, values);
    if (ctor == null) {
      return null;
    }

    final args = _buildConstructorArgs(ctor, values);
    if (args == null) {
      return null;
    }

    final instance = ctor.newInstance<T>(args.named, args.positional);
    if (instance == null) {
      return null;
    }

    _populateFields(instance as Object, type, values);

    final converted = _conversionService.convert(
      instance,
      Class.fromQualifiedName(type.getQualifiedName()),
    );
    return converted as T? ?? instance;
  }

  /// Resolves every bindable field of [targetClass] into a map of values.
  ///
  /// Handles direct lookups, recursive nested objects and type conversion. A
  /// field with no value is omitted, so callers can tell "absent" from "set to
  /// null".
  Future<Map<String, Object?>> _resolveValues(Class targetClass, String prefix, bool ignoreUnknown, bool validate) async {
    final values = <String, Object?>{};

    for (final field in targetClass.getFields()) {
      if (field.isStatic() || field.isConst()) continue;

      final fieldName = field.getName();
      final propertyKey = prefix.isEmpty ? fieldName : '$prefix.$fieldName';
      final fieldType = field.getReturnClass();

      Object? rawValue = _lookupRelaxedProperty(prefix, fieldName, fieldType);

      if (rawValue == null && !_isPrimitiveOrEnumOrCollection(fieldType)) {
        rawValue = await _createNestedInstance(fieldType, propertyKey);
      }

      if (rawValue != null) {
        if (fieldType.isInstance(rawValue)) {
          values[fieldName] = rawValue;
        } else if (_isPrimitiveOrEnumOrCollection(fieldType) || rawValue is String) {
          final converted = _conversionService.convert(rawValue, fieldType);
          if (converted != null) {
            values[fieldName] = converted;
          } else if (validate) {
            throw IllegalStateException(
              'Failed to convert environment property "$propertyKey" to type '
              '${fieldType.getSimpleName()} for field $fieldName of ${targetClass.getName()}',
            );
          }
        } else {
          values[fieldName] = rawValue;
        }
      } else if (validate) {
        throw IllegalStateException('Missing required configuration property: "$propertyKey"');
      } else if (!ignoreUnknown) {
        _logger.warn(
          'No environment property found for "$propertyKey" while binding '
          '${targetClass.getName()}.${field.getName()}',
        );
      }
    }

    return values;
  }

  /// Creates and binds a nested configuration object of [clazz] under [prefix].
  Future<Object?> _createNestedInstance(Class clazz, String prefix) async {
    bool validate = false;
    bool ignoreUnknown = true;
    if (clazz.hasDirectAnnotation<ConfigurationProperty>()) {
      final annotation = clazz.getDirectAnnotation<ConfigurationProperty>()!;
      validate = annotation.validate;
      ignoreUnknown = annotation.ignoreUnknownFields;
    }

    final values = await _resolveValues(clazz, prefix, ignoreUnknown, validate);
    final ctor = _selectConstructor(clazz, values) ??
        clazz.getNoArgConstructor() ??
        clazz.getDefaultConstructor();

    if (ctor == null) {
      _logger.error('No suitable constructor found for nested configuration class ${clazz.getName()}');
      return null;
    }

    final args = _buildConstructorArgs(ctor, values);
    if (args == null) {
      _logger.error('Constructor of nested configuration class ${clazz.getName()} cannot be satisfied');
      return null;
    }

    final result = ctor.newInstance(args.named, args.positional);
    if (result == null) {
      return null;
    }

    _populateFields(result, clazz, values);
    return _conversionService.convert(result, Class.fromQualifiedName(clazz.getQualifiedName()));
  }

  /// Picks the constructor that binds the most values without leaving a
  /// required parameter unsatisfied.
  ///
  /// Returns `null` when every constructor has an unsatisfied required
  /// parameter (or there are no parameterized constructors).
  Constructor? _selectConstructor(Class clazz, Map<String, Object?> values) {
    Constructor? best;
    int bestScore = -1;

    for (final ctor in clazz.getConstructors()) {
      final parameters = ctor.getParameters();
      if (parameters.isEmpty) continue;

      bool viable = true;
      int score = 0;

      for (final parameter in parameters) {
        if (values.containsKey(parameter.getName())) {
          score++;
        } else if (parameter.isRequired()) {
          viable = false;
          break;
        }
      }

      if (viable && score > bestScore) {
        best = ctor;
        bestScore = score;
      }
    }

    return best;
  }

  /// Builds constructor arguments from [values], or `null` when a required
  /// parameter has no value.
  _ConstructorArguments? _buildConstructorArgs(Constructor ctor, Map<String, Object?> values) {
    final args = _ConstructorArguments();

    for (final parameter in ctor.getParameters()) {
      final name = parameter.getName();
      final hasValue = values.containsKey(name);

      if (hasValue) {
        final value = values[name];
        if (parameter.isNamed()) {
          args.named[name] = value;
        } else {
          args.positional.add(value);
        }
      } else if (parameter.isNamed()) {
        if (parameter.isRequired()) {
          return null;
        }
      } else if (parameter.isRequired()) {
        return null;
      } else {
        // Optional positional parameters are trailing; stop so later
        // arguments keep their declared positions.
        break;
      }
    }

    return args;
  }

  /// Writes [resolvedValues] into the writable fields of [instance].
  void _populateFields(Object instance, Class clazz, Map<String, Object?> resolvedValues) {
    for (final field in clazz.getFields()) {
      if (field.isStatic() || field.isConst() || !field.isWritable()) continue;

      final name = field.getName();
      if (!resolvedValues.containsKey(name)) continue;

      final value = resolvedValues[name];
      final target = field.getReturnClass();

      if (value == null) {
        if (field.isNullable()) {
          field.setValue(instance, null);
        }
        continue;
      }

      final converted = target.isInstance(value) ? value : _conversionService.convert(value, target);
      if (converted != null && target.isInstance(converted)) {
        field.setValue(instance, converted);
      }
    }
  }

  /// Looks up [fieldName] under [prefix], trying exact, kebab-case and
  /// snake_case spellings in that order and converting each hit to
  /// [targetType].
  ///
  /// Conversion through the environment (rather than a plain string lookup)
  /// keeps structured values such as lists and maps typed: a `List<String>`
  /// property stays a list instead of being flattened to a string.
  Object? _lookupRelaxedProperty(String prefix, String fieldName, Class targetType) {
    final snake = fieldName
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match.group(1)}_${match.group(2)!.toLowerCase()}',
      )
      .toLowerCase();
    final kebab = snake.replaceAll('_', '-');

    final keys = <String>[
      prefix.isEmpty ? fieldName : '$prefix.$fieldName',
      prefix.isEmpty ? kebab : '$prefix.$kebab',
      prefix.isEmpty ? snake : '$prefix.$snake',
    ];

    for (final key in keys) {
      final value = _resolvedEnvironment.getPropertyAs(key, targetType);
      if (value != null) {
        return value;
      }
    }

    return null;
  }

  /// Whether [clazz] is a primitive-like, enum, core Dart or collection type
  /// that should be converted from a scalar rather than built as a nested
  /// object.
  bool _isPrimitiveOrEnumOrCollection(Class clazz) {
    final simple = clazz.getSimpleName();
    return clazz.isPrimitive() ||
        clazz.isEnum() ||
        clazz.getName().startsWith('dart.') ||
        simple == 'List' ||
        simple == 'Set' ||
        simple == 'Iterable' ||
        simple == 'Map';
  }
}

/// Holds resolved constructor arguments.
class _ConstructorArguments {
  /// Named arguments, keyed by parameter name.
  final Map<String, Object?> named = {};

  /// Positional arguments, in declaration order.
  final List<Object?> positional = [];
}
