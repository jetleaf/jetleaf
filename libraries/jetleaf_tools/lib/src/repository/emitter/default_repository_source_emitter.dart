import 'package:jetleaf_core/lang.dart';

import '../repository_contract_model.dart';
import '../repository_diagnostic.dart';
import '../type_ref.dart';
import 'repository_source_emitter.dart';

/// {@template jetleaf_tools_default_repository_source_emitter}
/// Default [RepositorySourceEmitter].
///
/// The emitter is deliberately conservative: any member kind it cannot
/// reproduce faithfully becomes a [RepositoryDiagnostic] and no source is
/// returned. This keeps generated output compilable instead of shipping a
/// best-effort class that fails later in the build.
///
/// ### Pipeline
/// 1. Validate the contract identity, generic arity and constructor shape.
/// 2. Classify every effective member: keep query methods, skip members the
///    Jetleaf base already implements (and `Object` members), and reject
///    unsupported shapes.
/// 3. Render the header, imports, class declaration and one override per
///    kept method.
///
/// The emitter is pure and deterministic: it never touches the filesystem,
/// and the same model plus library URI always produces the same source.
/// {@endtemplate}
final class DefaultRepositorySourceEmitter implements RepositorySourceEmitter {
  /// {@macro jetleaf_tools_default_repository_source_emitter}
  const DefaultRepositorySourceEmitter();

  /// Members already implemented by the `JetleafRepository` base.
  ///
  /// These are inherited with their typed signatures and must not be
  /// regenerated: doing so would duplicate dispatch and could narrow the
  /// base's parameter types. The list includes the `executor` field's
  /// synthetic getter and setter, because they are part of every repository's
  /// inherited interface even though they are not query methods.
  static const Set<String> BASE_IMPLEMENTED_METHODS = {
    'query',
    'queryIterable',
    'queryList',
    'querySet',
    'getDartType',
    'getIdType',
    'getType',
    'getId',
    'getExecutor',
    'setExecutor',
    'executor',
    'executor=',
    'findById',
    'findByProperty',
    'existsById',
    'findAll',
    'findAllById',
    'getCount',
    'count',
    'save',
    'saveAll',
    'deleteById',
    'delete',
    'deleteAllById',
    'deleteAllByEntities',
    'deleteAll',
    'findAllSorted',
    'findPage',
    'flush',
    'saveAndFlush',
    'saveAllAndFlush',
    'deleteAllInBatch',
    'deleteInBatch',
  };

  /// Members inherited from `Object`.
  ///
  /// They are never emitted: every Dart class already provides them, and an
  /// override would only add noise to the generated source.
  static const Set<String> OBJECT_MEMBERS = {
    'toString',
    'hashCode',
    'runtimeType',
    'noSuchMethod',
    '==',
  };

  /// Emits an implementation of [model].
  ///
  /// [implementationLibraryUri] is the `package:` URI of the generated file
  /// and is embedded in `Class.fromQualifiedName` metadata.
  ///
  /// The contract is validated first (identity, generic arity, no-argument
  /// constructor). Each effective member is then classified:
  /// - static and `Object` members are skipped;
  /// - accessors/operators are skipped when the base implements them, and
  ///   rejected otherwise;
  /// - base CRUD/query members are inherited, not regenerated;
  /// - concrete default methods are inherited when the contract can be
  ///   extended, and rejected otherwise;
  /// - generic methods and non-`Future` returns are rejected.
  ///
  /// Returns an emission with no source when any error was recorded, so a
  /// caller can never write a partial class.
  @override
  RepositorySourceEmission emit({
    required RepositoryContractModel model,
    required String implementationLibraryUri,
  }) {
    final diagnostics = <RepositoryDiagnostic>[];
    final contractName = model.contract.name;
    final implName = '${Constant.DATA_PROXY_IDENTIFIER}$contractName';

    // Adds an error diagnostic local to this emission.
    void error(String code, String message, {List<String> notes = const []}) {
      diagnostics.add(
        RepositoryDiagnostic(
          code: code,
          severity: RepositoryDiagnosticSeverity.error,
          message: message,
          notes: notes,
        ),
      );
    }

    if (contractName.isEmpty || model.contract.libraryUri.isEmpty) {
      error(
        RepositoryDiagnosticCodes.NOT_A_REPOSITORY_CONTRACT,
        'The contract has no fully resolved identity.',
      );
    }

    if (model.hasTypeParameters) {
      error(
        RepositoryDiagnosticCodes.UNSUPPORTED_MEMBER_KIND,
        '$contractName declares type parameters; generic repository contracts '
        'are not supported in this increment.',
      );
    }

    if (!model.hasNoArgConstructor) {
      error(
        RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
        '$contractName has no unnamed constructor without required parameters.',
      );
    }

    final methods = <RepositoryMethodModel>[];
    for (final method in model.methods) {
      // Static members and Object members are not part of the repository API.
      if (method.isStatic || OBJECT_MEMBERS.contains(method.name)) continue;

      // Accessors and operators have no query semantics.
      if (method.isGetter || method.isSetter || method.isOperator) {
        if (BASE_IMPLEMENTED_METHODS.contains(method.name)) continue;
        error(
          RepositoryDiagnosticCodes.UNSUPPORTED_MEMBER_KIND,
          '${method.name} is a getter, setter or operator; only methods are '
          'supported on generated repository contracts.',
        );
        continue;
      }

      // Base methods are inherited from JetleafRepository.
      if (BASE_IMPLEMENTED_METHODS.contains(method.name)) continue;

      if (!method.isAbstract) {
        // An extendable abstract class can keep its default method body by
        // inheritance. An implemented interface cannot.
        if (model.canExtend) continue;
        error(
          RepositoryDiagnosticCodes.UNIMPLEMENTABLE_CONCRETE_METHOD,
          '${method.name} has a concrete body, but $contractName can only be '
          'implemented, so the body cannot be preserved.',
        );
        continue;
      }

      if (method.hasTypeParameters) {
        error(
          RepositoryDiagnosticCodes.UNSUPPORTED_MEMBER_KIND,
          '${method.name} declares type parameters; generic repository methods '
          'are not supported in this increment.',
        );
        continue;
      }

      if (_futureValueType(method.returnType) == null) {
        error(
          RepositoryDiagnosticCodes.UNSUPPORTED_RETURN_TYPE,
          '${method.name} returns ${method.returnType.displayName}; repository '
          'query methods must return Future<T>.',
        );
        continue;
      }

      methods.add(method);
    }

    final hasError = !diagnostics.noneMatch((diagnostic) => diagnostic.severity == RepositoryDiagnosticSeverity.error);
    if (hasError) {
      return RepositorySourceEmission(
        implementationClassName: implName,
        diagnostics: diagnostics,
      );
    }

    final buffer = StringBuffer();
    _writeHeader(buffer, contractName);
    _writeImports(buffer, model, methods);

    // An extendable abstract class keeps its default methods by inheritance.
    // An interface class can only be implemented, so the generated class
    // extends the Jetleaf base and implements the contract instead.
    final declaration = model.canExtend
      ? 'final class $implName extends $contractName with Interceptable implements ClassGettable<$contractName> {'
      : 'final class $implName extends JetleafRepository<${model.entityType.displayName}, ${model.idType.displayName}> with Interceptable implements $contractName, ClassGettable<$contractName> {';

    buffer
      ..writeln("@Repository('${_escape(model.podName)}')")
      ..writeln(declaration)
      ..writeln(
        '  static Class<$contractName> '
        '${Constant.STATIC_REAL_CLASS_METHOD_NAME}() => '
        "Class.fromQualifiedName('${_escape('${model.contract.libraryUri}.$contractName')}');",
      )
      ..writeln('  late final Class<$contractName> _class = getRealClass();')
      ..writeln(
        '  late final Class<$implName> _implClass = '
        "Class.fromQualifiedName('${_escape('$implementationLibraryUri.$implName')}');",
      )
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Class<$contractName> toClass() => _class;')
      ..writeln();

    for (final method in methods) {
      _writeMethod(buffer, method);
    }

    buffer.writeln('}');

    return RepositorySourceEmission(
      implementationClassName: implName,
      source: buffer.toString(),
    );
  }

  /// Writes the generated-file header for [contractName].
  ///
  /// Starts with lint suppressions (generated code intentionally uses dynamic
  /// dispatch and implementation imports), then the shared Jetleaf header from
  /// [Constant.getHeader] with a repository-specific description.
  void _writeHeader(StringBuffer buffer, String contractName) {
    buffer
      ..writeln(
        '// ignore_for_file: type=lint, unused_import, unnecessary_cast, '
        'depend_on_referenced_packages, lines_longer_than_80_chars',
      )
      ..writeln('//')
      ..writeln(Constant.getHeader(description: "Data Repository Implementation for [$contractName]"))
      ..writeln();
  }

  /// Writes the imports required by [model] and the generated class.
  ///
  /// Framework imports cover the repository base, annotations and interception.
  /// The contract library provides the user's declaration. Every library
  /// referenced by an emitted method's signature is imported too, because
  /// importing the contract does not re-export the types it merely imports.
  /// Types of methods that are not emitted are ignored, `dart:core` is
  /// skipped because it is implicit, and `jetleaf_core/src/...` libraries are
  /// skipped because the public barrels already expose them.
  ///
  /// `jetleaf_data/repository.dart` is imported with `hide Repository`
  /// because it exports a contract class with the same name as the
  /// `@Repository` annotation.
  void _writeImports(StringBuffer buffer, RepositoryContractModel model, List<RepositoryMethodModel> methods) {
    final uris = <String>{
      Constant.DART_ASYNC_LIBRARY,
      'package:jetleaf_core/intercept.dart',
      'package:jetleaf_core/lang.dart',
      'package:jetleaf_data/annotation.dart',
      Constant.JETLEAF_DATA_REPOSITORY_LIBRARY,
      if (model.contract.libraryUri.isNotEmpty) ...{
        model.contract.libraryUri
      },
    };

    for (final type in _allTypes(model, methods)) {
      for (final nested in _walk(type)) {
        final uri = nested.libraryUri;
        if (uri == null || uri.isEmpty) continue;
        if (uri.startsWith(Constant.DART_CORE_LIBRARY)) continue;
        // The framework barrels below already expose every core type used by
        // generated code; importing their implementation libraries would be
        // redundant and violates the public-import rule.
        if (uri.startsWith('${Constant.PACKAGE_URI_PREFIX}jetleaf_core/src/')) {
          continue;
        }
        uris.add(uri);
      }
    }

    final sorted = uris.toList()..sort();
    for (final uri in sorted) {
      // jetleaf_data/repository.dart exports a `Repository` contract that
      // collides with the `@Repository` annotation imported from
      // jetleaf_data/annotation.dart. Generated code only needs the contract
      // hierarchy, so the colliding declaration is hidden.
      final hide = uri == Constant.JETLEAF_DATA_REPOSITORY_LIBRARY ? ' hide Repository' : '';
      buffer.writeln("import '$uri'$hide;");
    }
    buffer.writeln();
  }

  /// Every type mentioned by [model] or by one of the emitted [methods]:
  /// entity, identifier, returns and parameters.
  Iterable<TypeRef> _allTypes(RepositoryContractModel model, List<RepositoryMethodModel> methods) sync* {
    yield model.entityType;
    yield model.idType;
    for (final method in methods) {
      yield method.returnType;
      for (final parameter in method.parameters) {
        yield parameter.type;
      }
    }
  }

  /// Yields [type] and every nested type argument.
  Iterable<TypeRef> _walk(TypeRef type) sync* {
    yield type;
    for (final argument in type.arguments) {
      yield* _walk(argument);
    }
  }

  /// Writes one query-method override.
  ///
  /// The override reproduces the declared annotations (`@Query` with its
  /// `nativeQuery` flag, `@Modifying` with `clearAutomatically`) and the exact
  /// Dart signature, including `@Param` bindings and default values. The body
  /// wraps the query in `when(...)` so `RepositoryMethodInterceptor` binds the
  /// invocation before `query()` reads it; the generated class is passed as
  /// the dispatch class so its `@Repository` metadata is visible.
  void _writeMethod(StringBuffer buffer, RepositoryMethodModel method) {
    final valueType = _futureValueType(method.returnType)!;

    buffer.writeln('  @override');
    if (method.query.isDeclared) {
      final native = method.query.nativeQuery ? ', nativeQuery: true' : '';
      buffer.writeln("  @Query('${_escape(method.query.query!)}'$native)");
    }
    if (method.query.isModifying) {
      final clear =
          method.query.clearAutomatically ? 'clearAutomatically: true' : '';
      buffer.writeln('  @Modifying($clear)');
    }

    buffer
      ..writeln(
        '  ${method.returnType.displayName} ${method.name}'
        '${_parameterList(method)} {',
      )
      ..writeln('    return when<${valueType.displayName}>(')
      ..writeln('      ${_invocator(valueType)},')
      ..writeln('      this,')
      ..writeln("      '${method.name}',")
      ..writeln('      ${_executableArgument(method)},')
      ..writeln('      _implClass,')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln();
  }

  /// Rebuilds the Dart parameter list of [method].
  ///
  /// Required positional parameters come first, then optional positional ones
  /// in `[]`, then named ones in `{}`. `required` is kept for named
  /// parameters, `@Param` annotations are re-emitted, and default values are
  /// reproduced verbatim.
  String _parameterList(RepositoryMethodModel method) {
    final requiredPositional = <String>[];
    final optionalPositional = <String>[];
    final named = <String>[];

    for (final parameter in method.parameters) {
      final annotation = parameter.paramName == null
        ? ''
        : "@Param('${_escape(parameter.paramName!)}') ";
      final defaultCode = parameter.defaultValueCode == null
        ? ''
        : ' = ${parameter.defaultValueCode}';
      final declaration = '$annotation${parameter.type.displayName} ${parameter.name}$defaultCode';

      if (parameter.isNamed) {
        named.add(parameter.isRequired ? 'required $declaration' : declaration);
      } else if (parameter.isOptional) {
        optionalPositional.add(declaration);
      } else {
        requiredPositional.add(declaration);
      }
    }

    final parts = <String>[
      ...requiredPositional,
      if (optionalPositional.isNotEmpty) '[${optionalPositional.join(', ')}]',
      if (named.isNotEmpty) '{${named.join(', ')}}',
    ];
    return '(${parts.join(', ')})';
  }

  /// Builds the `ExecutableArgument` describing [method]'s call arguments.
  ///
  /// Every declared parameter is forwarded, so defaults are passed explicitly
  /// and the binder sees the same values the method body received. Positional
  /// arguments keep declaration order; named arguments become a map.
  String _executableArgument(RepositoryMethodModel method) {
    final positional = [
      for (final parameter in method.parameters) ...[
        if (!parameter.isNamed) parameter.name
      ],
    ];
    final named = [
      for (final parameter in method.parameters) ...[
        if (parameter.isNamed) "'${parameter.name}': ${parameter.name}"
      ],
    ];

    final parts = <String>[
      if (positional.isNotEmpty) 'positional: [${positional.join(', ')}]',
      if (named.isNotEmpty) 'named: {${named.join(', ')}}',
    ];
    return 'ExecutableArgument.optional(${parts.join(', ')})';
  }

  /// Builds the closure passed to `when` for a [value] result type.
  ///
  /// The shape is chosen from the declared result type:
  /// - `void` awaits the query without a value;
  /// - `Page<E>` / `Slice<E>` fetch `Page<dynamic>` and remap it with
  ///   `Page.map<E>`; this is required because Dart generics are invariant and
  ///   the proxy can only build `SimplePage<dynamic>`, which cannot be cast to
  ///   `Page<E>`. The generated method knows `E`, so it adapts instead of
  ///   casting. A missing executor throws (or returns `null` for a nullable
  ///   declaration);
  /// - `List<E>`, `Set<E>` and `Iterable<E>` use the matching query helper;
  /// - `int` and `bool` convert with an explicit null fallback;
  /// - every other type uses `query<T>()` and lets the shared executor enforce
  ///   cardinality.
  String _invocator(TypeRef value) {
    if (value.kind == TypeRefKind.voidType) {
      return '() async { await query(); }';
    }

    if (value.kind == TypeRefKind.interfaceType) {
      // Page and Slice are invariant in Dart: the proxy builds a
      // SimplePage<dynamic>, which cannot be cast to Page<Entity>. The
      // generated method knows the element type, so it maps the dynamic page
      // into a correctly typed one instead.
      if (value.arguments.length == 1 && (value.name == 'Page' || value.name == 'Slice') && (value.libraryUri?.startsWith('${Constant.PACKAGE_URI_PREFIX}jetleaf_data/') ?? false)) {
        final element = value.arguments.single.displayName;
        final onNull = value.isNullable
          ? 'return null;'
          : "throw StateError('No repository executor available');";
        return '() async {\n'
          '        final result = await query<${value.name}<dynamic>>();\n'
          '        if (result == null) {\n'
          '          $onNull\n'
          '        }\n'
          '        return result.map((item) => item as $element);\n'
          '      }';
      }

      switch (value.name) {
        case 'List' when value.arguments.length == 1:
          return '() => queryList<${value.arguments.single.displayName}>()';
        case 'Set' when value.arguments.length == 1:
          return '() => querySet<${value.arguments.single.displayName}>()';
        case 'Iterable' when value.arguments.length == 1:
          return '() => queryIterable<${value.arguments.single.displayName}>()';
        case 'int':
          return '() async => await query<int>() ?? 0';
        case 'bool':
          return '() async => await query<bool>() ?? false';
      }
    }

    if (value.isNullable) {
      return '() => query<${value.displayName}>()';
    }
    return '() async => (await query<${value.displayName}>()) as ${value.displayName}';
  }

  /// Returns the `T` of a `Future<T>` return type, or `null` when the type is
  /// not a non-nullable async future.
  ///
  /// Repository query methods must be asynchronous; a nullable `Future?` is
  /// also rejected because invoking it is not meaningful.
  TypeRef? _futureValueType(TypeRef returnType) {
    if (returnType.name != 'Future' || returnType.arguments.length != 1 || returnType.isNullable) {
      return null;
    }
    return returnType.arguments.single;
  }

  /// Escapes [value] for a single-quoted Dart string literal.
  ///
  /// Backslashes are doubled first, then single quotes and dollar signs are
  /// escaped so the result cannot terminate the literal or start
  /// interpolation.
  String _escape(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll("'", "\\'")
    .replaceAll(r'$', r'\$');
}
