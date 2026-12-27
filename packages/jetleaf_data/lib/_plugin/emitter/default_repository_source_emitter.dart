import 'package:jetleaf_core/lang.dart';

import '../contract/repository_contract_model.dart';
import '../contract/repository_diagnostic.dart';
import '../contract/type_ref.dart';
import './repository_source_emitter.dart';

/// {@template jetleaf_data_default_repository_source_emitter}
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
  /// {@macro jetleaf_data_default_repository_source_emitter}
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
    'queryStream',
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
    'createPage',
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
  static const Set<String> OBJECT_MEMBERS = {    'toString',
    'hashCode',
    'runtimeType',
    'noSuchMethod',
    '==',
  };

  /// Version of the descriptor schema emitted into generated repositories.
  ///
  /// Must match `GeneratedRepositoryDescriptor.CURRENT_VERSION` in
  /// `jetleaf_data`. The value is emitted as a literal so a stale generated
  /// file is rejected by a newer runtime; it must never be emitted as a
  /// reference to the runtime constant, which would always match.
  static const int DESCRIPTOR_VERSION = 1;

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

    if (!model.canExtend && !model.hasNoArgConstructor) {
      error(
        RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
        '$contractName has no unnamed constructor without required parameters, '
        'and it can only be implemented (constructors cannot be forwarded).',
      );
    }

    final generativeConstructors = model.constructors.where((constructor) => !constructor.isFactory).toList();
    if (model.canExtend && generativeConstructors.isEmpty) {
      error(
        RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
        '$contractName declares only factory constructors; an extendable class '
        'needs at least one generative constructor.',
      );
    }

    // Fragment methods are delegated to their fragment implementation and
    // take precedence over derived queries with the same name.
    final fragmentBindings = <({
      RepositoryFragmentModel fragment,
      String implementation,
      String field,
      String parameter,
    })>[];
    final fragmentMethods = <String, ({RepositoryFragmentModel fragment, RepositoryMethodModel method})>{};
    final fragmentMemberNames = <String>{};
    final usedFragmentNames = <String>{};

    for (var i = 0; i < model.fragments.length; i++) {
      final fragment = model.fragments[i];
      final base = _lowerFirst(fragment.contract.name);
      final suffix = usedFragmentNames.add(base) ? '' : '$i';
      final parameter = '$base$suffix';
      final implementation = fragment.getImplementationName();
      fragmentBindings.add((
        fragment: fragment,
        // The generated repository itself implements the fragment interface,
        // so resolving the interface by type would find the pod currently
        // being created. Bind the conventional implementation instead.
        implementation: implementation,
        field: '_$parameter',
        parameter: parameter,
      ));

      for (final method in fragment.methods) {
        if (method.isOperator) {
          error(
            RepositoryDiagnosticCodes.UNSUPPORTED_MEMBER_KIND,
            'Fragment member ${method.name} is an operator; only methods, '
            'getters and setters can be delegated.',
          );
          continue;
        }

        fragmentMemberNames.add(method.name);
        final key = _memberKey(method);
        final existing = fragmentMethods[key];
        if (existing != null) {
          // The same method reached through two fragments of one inheritance
          // chain is not a conflict: the fragment implementation inherits it.
          if (_methodSignature(existing.method) == _methodSignature(method)) {
            continue;
          }
          error(
            RepositoryDiagnosticCodes.FRAGMENT_METHOD_CONFLICT,
            'Fragment method ${method.name} is declared with different '
            'signatures by ${existing.fragment.contract.name} and '
            '${fragment.contract.name}; delegation would be ambiguous.',
          );
          continue;
        }

        fragmentMethods[key] = (fragment: fragment, method: method);
      }
    }

    final methods = <RepositoryMethodModel>[];
    final interfaceProjections = <String, ({RepositoryProjectionModel projection, String entityName})>{};
    final projectionNames = <String, String>{};
    for (final method in model.methods) {
      // Static members and Object members are not part of the repository API.
      if (method.isStatic || OBJECT_MEMBERS.contains(method.name)) continue;

      // Fragment methods are delegated, not executed as queries.
      if (fragmentMemberNames.contains(method.name)) continue;

      // Accessors and operators have no query semantics.
      if (method.isGetter || method.isSetter || method.isOperator) {
        if (BASE_IMPLEMENTED_METHODS.contains(method.name)) continue;
        // A concrete accessor declared by an extendable contract is inherited.
        if (model.canExtend && !method.isAbstract) continue;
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

      final streamValue = _streamValueType(method.returnType);
      if (_futureValueType(method.returnType) == null && streamValue == null) {
        error(
          RepositoryDiagnosticCodes.UNSUPPORTED_RETURN_TYPE,
          '${method.name} returns ${method.returnType.displayName}; repository '
          'query methods must return Future<T> or Stream<T>.',
        );
        continue;
      }
      if (streamValue != null && method.projection != null) {
        error(
          RepositoryDiagnosticCodes.UNSUPPORTED_RETURN_TYPE,
          '${method.name} streams a projection; projection streams are not '
          'supported in this increment.',
        );
        continue;
      }

      final projection = method.projection;
      if (projection != null && projection.isInterface) {
        RepositoryProjectionMemberModel? invalidMember;
        for (final member in projection.members) {
          if (!member.isGetter) {
            invalidMember = member;
            break;
          }
        }
        if (invalidMember != null) {
          error(
            RepositoryDiagnosticCodes.UNSUPPORTED_RETURN_TYPE,
            '${method.name} returns the interface projection '
            '${projection.type.name}, but ${invalidMember.name} is not a getter. '
            'Interface projections may only declare getters.',
          );
          continue;
        }

        final existingName = projectionNames[projection.type.name];
        if (existingName != null && existingName != projection.type.toString()) {
          error(
            RepositoryDiagnosticCodes.UNSUPPORTED_RETURN_TYPE,
            'Two interface projections are named ${projection.type.name}: '
            '$existingName and ${projection.type}.',
          );
          continue;
        }
        projectionNames[projection.type.name] = projection.type.toString();
        interfaceProjections[projection.type.toString()] = (
          projection: projection,
          entityName: model.entityType.displayName,
        );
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

    for (final annotation in _podAnnotations(model)) {
      buffer.writeln(annotation);
    }

    // An extendable abstract class keeps its default methods by inheritance.
    // An interface class can only be implemented, so the generated class
    // extends the Jetleaf base and implements the contract instead. A
    // @RepositoryDefinition contract has no repository root at all, so it also
    // needs the Jetleaf base for its default query methods.
    final extendsContract = model.canExtend && model.contractRoots.isNotEmpty;
    final declaration = extendsContract
      ? 'final class $implName extends $contractName with Interceptable implements ClassGettable<$contractName> {'
      : 'final class $implName extends JetleafRepository<${model.entityType.displayName}, ${model.idType.displayName}> with Interceptable implements $contractName, ClassGettable<$contractName> {';

    buffer
      ..writeln("@Repository('${_escape(model.podName)}')")
      ..writeln(declaration)
      ..writeln(
        '  static Class<$contractName> ${Constant.STATIC_REAL_CLASS_METHOD_NAME}() => '
        "Class.fromQualifiedName('${_escape('${model.contract.libraryUri}.$contractName')}');",
      )
      ..writeln()
      ..writeln('  late final Class<$contractName> _class = getRealClass();')
      ..writeln()
      ..writeln('  static const int DESCRIPTOR_VERSION = $DESCRIPTOR_VERSION;')
      ..writeln()
      ..writeln('  static Class<$implName> _createImplClass() {')
      ..writeln('    GeneratedRepositoryDescriptor.ensureCompatible(DESCRIPTOR_VERSION);')
      ..writeln("    return Class.fromQualifiedName('${_escape('$implementationLibraryUri.$implName')}');")
      ..writeln('  }')
      ..writeln()
      ..writeln('  late final Class<$implName> _implClass = _createImplClass();')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Class<$contractName> toClass() => _class;')
      ..writeln();

    // Fragment implementations are constructor dependencies, so they are
    // declared as fields first.
    for (final binding in fragmentBindings) {
      buffer
        ..writeln('  final ${binding.implementation} ${binding.field};')
        ..writeln();
    }

    final fragmentParameters = [
      for (final binding in fragmentBindings)
        '${binding.implementation} ${binding.parameter}',
    ];
    final fragmentInitializers = [
      for (final binding in fragmentBindings)
        '${binding.field} = ${binding.parameter}',
    ];

    void writeConstructor(String suffix, String superParameters) {
      final parameters = <String>[
        if (superParameters.isNotEmpty) superParameters,
        ...fragmentParameters,
      ].join(', ');
      final initializers = fragmentInitializers.isEmpty
          ? ''
          : ' : ${fragmentInitializers.join(', ')}';
      buffer
        ..writeln('  $implName$suffix($parameters)$initializers;')
        ..writeln();
    }

    // When the contract is extended, its constructors must be forwarded.
    // Super parameters keep the exact parameter shape and let the super
    // constructor provide types and defaults.
    if (model.canExtend) {
      for (final constructor in generativeConstructors) {
        if (constructor.name.startsWith('_')) continue; // not inherited
        final hasPrivateNamed = constructor.parameters.any(
          (parameter) => parameter.isNamed && parameter.name.startsWith('_'),
        );
        if (hasPrivateNamed) {
          error(
            RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
            'Constructor ${constructor.name} of $contractName has a private '
            'named parameter and cannot be forwarded from another library.',
          );
          continue;
        }
        if (constructor.isDefault &&
            constructor.parameters.isEmpty &&
            fragmentBindings.isEmpty) {
          continue;
        }

        writeConstructor(
          constructor.name.isEmpty ? '' : '.${constructor.name}',
          _constructorParameters(constructor),
        );
      }
    } else if (fragmentBindings.isNotEmpty) {
      // The base repository has a no-arg constructor; only fragment
      // dependencies need forwarding.
      writeConstructor('', '');
    }

    for (final method in methods) {
      _writeMethod(buffer, method, model.entityType.displayName);
    }

    for (final entry in fragmentMethods.entries) {
      final binding = fragmentBindings.firstWhere(
        (candidate) => candidate.fragment == entry.value.fragment,
      );
      _writeFragmentMethod(buffer, binding.field, entry.value.method);
    }

    buffer.writeln('}');

    for (final entry in interfaceProjections.values) {
      _writeInterfaceProjection(
        buffer,
        entry.projection,
        entry.entityName,
      );
    }

    return RepositorySourceEmission(
      implementationClassName: implName,
      source: buffer.toString(),
    );
  }

  /// Renders the pod-semantic annotations preserved from the contract.
  ///
  /// `@Repository` is emitted separately (normalized), so this only covers
  /// `@Primary`, `@Lazy`, `@Scope` and `@Profile`. Values are escaped for
  /// single-quoted Dart strings.
  List<String> _podAnnotations(RepositoryContractModel model) => [
    if (model.isPrimary) '@Primary()',
    if (model.isLazy) '@Lazy()',
    if (model.scope != null) "@Scope('${_escape(model.scope!)}')",
    if (model.profiles.isNotEmpty)
      "@Profile([${model.profiles.map((profile) => "'${_escape(profile)}'").join(', ')}]"
          "${model.negateProfiles ? ', negate: true' : ''})",
  ];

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
      'package:jetleaf_data/repository.dart',
      if (model.isPrimary || model.isLazy || model.scope != null || model.profiles.isNotEmpty)
        'package:jetleaf_core/annotation.dart',
      if (model.contract.libraryUri.isNotEmpty) ...{
        model.contract.libraryUri
      },
    };

    for (final type in _allTypes(model, methods)) {
      for (final nested in _walk(type)) {
        final uri = nested.libraryUri;
        if (uri == null || uri.isEmpty) continue;
        if (uri.startsWith(Constant.DART_CORE_LIBRARY)) continue;
        final publicUri = _publicLibraryFor(uri);
        if (publicUri == null) continue;
        uris.add(publicUri);
      }
    }

    // Fragment interfaces appear in constructor parameters and fields.
    for (final fragment in model.fragments) {
      if (fragment.contract.libraryUri.isNotEmpty) {
        final publicUri = _publicLibraryFor(fragment.contract.libraryUri);
        if (publicUri != null) uris.add(publicUri);
      }
    }

    // Projection types appear in generated signatures and constructor calls.
    for (final method in methods) {
      final projection = method.projection;
      if (projection != null && projection.type.libraryUri.isNotEmpty) {
        final publicUri = _publicLibraryFor(projection.type.libraryUri);
        if (publicUri != null) uris.add(publicUri);
      }
    }

    final sorted = uris.toList()..sort();
    for (final uri in sorted) {
      // jetleaf_data/repository.dart exports a `Repository` contract that
      // collides with the `@Repository` annotation imported from
      // jetleaf_data/annotation.dart. Generated code only needs the contract
      // hierarchy, so the colliding declaration is hidden.
      final hide = uri == 'package:jetleaf_data/repository.dart' ? ' hide Repository' : '';
      buffer.writeln("import '$uri'$hide;");
    }
    buffer.writeln();
  }

  /// Maps a type's declaring library to an importable public library.
  ///
  /// Framework implementation libraries must never be imported by generated
  /// code. `jetleaf_core/src/...` is covered by the core barrels already
  /// imported (`lang.dart`, `intercept.dart`), so it returns `null`.
  /// `jetleaf_data/src/...` maps to the unified `jetleaf_data.dart` export,
  /// which re-exports paging, query, mapping, driver and repository types
  /// (with `Repository` hidden where appropriate).
  ///
  /// Any other URI is already a user or dependency library and is returned
  /// unchanged.
  String? _publicLibraryFor(String uri) {
    if (uri.startsWith('${Constant.PACKAGE_URI_PREFIX}jetleaf_core/src/')) {
      return null;
    }
    if (uri.startsWith('${Constant.PACKAGE_URI_PREFIX}jetleaf_data/src/')) {
      return '${Constant.PACKAGE_URI_PREFIX}jetleaf_data/jetleaf_data.dart';
    }
    return uri;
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
  void _writeMethod(StringBuffer buffer, RepositoryMethodModel method, String entityName) {
    final streamValue = _streamValueType(method.returnType);
    if (streamValue != null) {
      _writeStreamMethod(buffer, method, streamValue);
      return;
    }
    if (method.projection != null) {
      _writeProjectionMethod(buffer, method, entityName);
      return;
    }
    final valueType = _futureValueType(method.returnType)!;

    buffer.writeln('  @override');
    if (method.query.isDeclared) {
      final native = method.query.nativeQuery ? ', nativeQuery: true' : '';
      buffer.writeln("  @Query('${_escape(method.query.query!)}'$native)");
    }
    if (method.query.isModifying) {
      final clear = method.query.clearAutomatically ? 'clearAutomatically: true' : '';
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

  /// Rebuilds a forwarding constructor parameter list for [constructor].
  ///
  /// Uses super parameters (`super.name`) so the generated constructor keeps
  /// the contract's exact parameter shape while the super constructor supplies
  /// types and default values. Required named parameters keep `required`;
  /// optional positional parameters stay in `[]` and named ones in `{}`.
  String _constructorParameters(RepositoryConstructorModel constructor) {
    final positional = <String>[];
    final optionalPositional = <String>[];
    final named = <String>[];

    for (final parameter in constructor.parameters) {
      final name = parameter.name;
      if (parameter.isNamed) {
        named.add(parameter.isRequired ? 'required super.$name' : 'super.$name');
      } else if (parameter.isOptional) {
        optionalPositional.add('super.$name');
      } else {
        positional.add('super.$name');
      }
    }

    return <String>[
      ...positional,
      if (optionalPositional.isNotEmpty) '[${optionalPositional.join(', ')}]',
      if (named.isNotEmpty) '{${named.join(', ')}}',
    ].join(', ');
  }

  /// Writes a delegation override for a fragment method.
  ///
  /// The signature is reproduced exactly and the body forwards to the
  /// injected [field]. Getters and setters are delegated with their accessor
  /// syntax; ordinary methods forward their declared arguments (including
  /// explicit type arguments for generic methods). No `when(...)` is used: the
  /// fragment implementation, not the query engine, executes the call.
  ///
  /// ### Parameters
  /// - [field]: the private field holding the fragment implementation.
  /// - [method]: the fragment member to delegate.
  void _writeFragmentMethod(StringBuffer buffer, String field, RepositoryMethodModel method) {
    if (method.isGetter) {
      buffer
        ..writeln('  @override')
        ..writeln('  ${method.returnType.displayName} get ${method.name} => '
            '$field.${method.name};')
        ..writeln();
      return;
    }

    if (method.isSetter) {
      final name = method.name.endsWith('=')
          ? method.name.substring(0, method.name.length - 1)
          : method.name;
      final value = method.parameters.isEmpty ? 'value' : method.parameters.first.name;
      buffer
        ..writeln('  @override')
        ..writeln('  set $name${_parameterList(method)} => $field.$name = $value;')
        ..writeln();
      return;
    }

    final typeArguments = method.typeParameterNames.isEmpty
        ? ''
        : '<${method.typeParameterNames.join(', ')}>';
    buffer
      ..writeln('  @override')
      ..writeln('  ${method.returnType.displayName} ${method.name}'
          '${method.typeParametersSource}${_parameterList(method)} =>')
      ..writeln('      $field.${method.name}$typeArguments'
          '(${_methodCallArguments(method)});')
      ..writeln();
  }

  /// Stable signature of [method], matching the resolver's fragment dedupe.
  ///
  /// It pairs the name with the return type and the parameter types, so an
  /// inherited method is recognized as the same while a same-name member with
  /// a different signature is a real conflict.
  String _methodSignature(RepositoryMethodModel method) => [
        method.name,
        method.returnType.displayName,
        for (final parameter in method.parameters)
          '${parameter.isNamed ? 'named ' : ''}${parameter.type.displayName}',
      ].join('|');

  /// Distinguishes a getter from a setter with the same property name.
  ///
  /// Both are ordinary members of the fragment, but they are different
  /// declarations and must not be treated as a duplicate.
  String _memberKey(RepositoryMethodModel method) {
    if (method.isGetter) return 'get:${method.name}';
    if (method.isSetter) return 'set:${method.name}';
    return 'method:${method.name}';
  }

  /// Renders the call arguments of [method] in declaration order.
  ///
  /// Named parameters are passed as `name: name`; positional ones as `name`.
  String _methodCallArguments(RepositoryMethodModel method) => [
    for (final parameter in method.parameters)
      if (parameter.isNamed)
        '${parameter.name}: ${parameter.name}'
      else
        parameter.name,
  ].join(', ');

  /// Lower-cases the first character of [input].
  ///
  /// Used to derive fragment field and parameter names from interface names.
  static String _lowerFirst(String input) =>
      input.isEmpty ? input : input[0].toLowerCase() + input.substring(1);

  /// Writes an override that queries the entity and maps it to a projection.
  ///
  /// Supports single values, `List`, `Set`, `Iterable`, `Page` and `Slice`
  /// projections. The entity is queried with its own type, so the query engine
  /// keeps full metadata, and the projection constructor is filled from
  /// parameter names matched to entity getters.
  void _writeProjectionMethod(
    StringBuffer buffer,
    RepositoryMethodModel method,
    String entityName,
  ) {
    final valueType = _futureValueType(method.returnType)!;

    buffer.writeln('  @override');
    if (method.query.isDeclared) {
      final native = method.query.nativeQuery ? ', nativeQuery: true' : '';
      buffer.writeln("  @Query('${_escape(method.query.query!)}'$native)");
    }
    if (method.query.isModifying) {
      final clear = method.query.clearAutomatically ? 'clearAutomatically: true' : '';
      buffer.writeln('  @Modifying($clear)');
    }

    buffer
      ..writeln('  ${method.returnType.displayName} ${method.name}'
          '${_parameterList(method)} {')
      ..writeln('    return when<${valueType.displayName}>(')
      ..writeln('      ${_projectionInvocator(method, entityName)},')
      ..writeln('      this,')
      ..writeln("      '${method.name}',")
      ..writeln('      ${_executableArgument(method)},')
      ..writeln('      _implClass,')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln();
  }

  /// Builds the closure that queries the entity and constructs the projection.
  ///
  /// The container (single, `List`, `Set`, `Iterable`, `Page`, `Slice`) is read
  /// from the declared return type. A nullable single projection returns
  /// `null` when no entity exists; a required one relies on the executor's
  /// cardinality contract and unwraps with `!`.
  String _projectionInvocator(RepositoryMethodModel method, String entityName) {
    final valueType = _futureValueType(method.returnType)!;
    final projection = method.projection!;

    String call(String entity) => _projectionCall(projection, entity);

    if (_isPagingType(valueType, 'Page') || _isPagingType(valueType, 'Slice')) {
      final container = _isPagingType(valueType, 'Page') ? 'Page' : 'Slice';
      return '() async {\n'
          '        final result = await query<$container<dynamic>>();\n'
          '        if (result == null) {\n'
          "          throw IllegalStateException('No repository executor available');\n"
          '        }\n'
          '        return result.map((item) {\n'
          '          final entity = item as $entityName;\n'
          '          return ${call('entity')};\n'
          '        });\n'
          '      }';
    }

    if (valueType.kind == TypeRefKind.interfaceType &&
        valueType.arguments.length == 1) {
      final name = valueType.name;
      if (name == 'List' || name == 'Set' || name == 'Iterable') {
        final query = name == 'List'
          ? 'queryList'
          : name == 'Set'
              ? 'querySet'
              : 'queryIterable';
        final collector = name == 'List' ? '.toList()' : name == 'Set' ? '.toSet()' : '';
        return '() async {\n'
            '        final entities = await $query<$entityName>();\n'
            '        return entities.map((entity) => ${call('entity')})$collector;\n'
            '      }';
      }
    }

    if (valueType.isNullable) {
      return '() async {\n'
          '        final entity = await query<$entityName?>();\n'
          '        if (entity == null) return null;\n'
          '        return ${call('entity')};\n'
          '      }';
    }

    return '() async {\n'
        '        final entity = (await query<$entityName>())!;\n'
        '        return ${call('entity')};\n'
        '      }';
  }

  /// Name of the generated implementation of an interface projection.
  ///
  /// The `Projection_` suffix keeps it distinct from the repository
  /// implementations without needing to escape a dollar sign.
  String _interfaceProjectionName(RepositoryProjectionModel projection) =>
      '${Constant.DATA_PROXY_IDENTIFIER}Projection_${projection.type.name}';

  /// Writes the generated implementation of an interface projection.
  ///
  /// The class wraps the entity and forwards every getter by name. Getters
  /// whose name does not exist on [entityName] are rejected later by the
  /// resolved-source validator.
  void _writeInterfaceProjection(
    StringBuffer buffer,
    RepositoryProjectionModel projection,
    String entityName,
  ) {
    final name = _interfaceProjectionName(projection);
    buffer
      ..writeln('/// Generated implementation of the interface projection '
          '[${projection.type.name}].')
      ..writeln('final class $name implements ${projection.type.name} {')
      ..writeln('  /// Wraps the projected entity.')
      ..writeln('  const $name(this._entity);')
      ..writeln()
      ..writeln('  /// The projected entity.')
      ..writeln('  final $entityName _entity;');

    for (final member in projection.members) {
      buffer
        ..writeln()
        ..writeln('  @override')
        ..writeln('  ${member.returnType} get ${member.name} => '
            '_entity.${member.name};');
    }

    buffer
      ..writeln('}')
      ..writeln();
  }

  /// Whether [type] is the Jetleaf paging type [name] (`Page` or `Slice`).
  bool _isPagingType(TypeRef type, String name) =>
      type.kind == TypeRefKind.interfaceType &&
      type.name == name &&
      type.arguments.length == 1 &&
      (type.libraryUri?.startsWith('${Constant.PACKAGE_URI_PREFIX}jetleaf_data/') ??
          false);

  /// Renders the projection constructor call for [entity].
  ///
  /// Positional parameters are passed in declaration order; named ones as
  /// `name: entity.name`. Parameter names must exist as entity getters, which
  /// the resolved-source validator checks.
  String _projectionCall(
    RepositoryProjectionModel projection,
    String entity,
  ) {
    if (projection.isInterface) {
      return '${_interfaceProjectionName(projection)}($entity)';
    }

    final arguments = projection.parameters
        .map((parameter) => parameter.isNamed
          ? '${parameter.name}: $entity.${parameter.name}'
          : '$entity.${parameter.name}',
        )
        .join(', ');
    final constructor = projection.constructorName.isEmpty ? '' : '.${projection.constructorName}';
    return '${projection.type.name}$constructor($arguments)';
  }

  /// Writes a `Stream<T>` override.
  ///
  /// The method returns a lazy stream built by `queryStream(...)`, so the
  /// statement is rendered and executed only when the caller listens, rows are
  /// yielded as the cursor produces them, and cancelling the subscription
  /// closes the cursor. `when(...)` still binds the invocation for the
  /// interceptor; it resolves to the stream itself rather than draining it.
  void _writeStreamMethod(
    StringBuffer buffer,
    RepositoryMethodModel method,
    TypeRef value,
  ) {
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
      ..writeln('  ${method.returnType.displayName} ${method.name}'
          '${_parameterList(method)} async* {')
      ..writeln('    final stream = await when<Stream<${value.displayName}>>(')
      ..writeln('      () async => queryStream<${value.displayName}>(),')
      ..writeln('      this,')
      ..writeln("      '${method.name}',")
      ..writeln('      ${_executableArgument(method)},')
      ..writeln('      _implClass,')
      ..writeln('    );')
      ..writeln('    yield* stream;')
      ..writeln('  }')
      ..writeln();
  }

  /// Returns the `T` of a `Stream<T>` return type, or `null` when the type is
  /// not a non-nullable stream.
  TypeRef? _streamValueType(TypeRef returnType) {
    if (returnType.name != 'Stream' || returnType.arguments.length != 1 || returnType.isNullable) {
      return null;
    }
    return returnType.arguments.single;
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
      // Page and Slice are produced by the repository's typed page factory:
      // the executor invokes `Repository.createPage` on an instance whose
      // type arguments are reified, so the result is a real `Page<Entity>`.
      if (value.arguments.length == 1 &&
          (value.name == 'Page' || value.name == 'Slice') &&
          (value.libraryUri?.startsWith('${Constant.PACKAGE_URI_PREFIX}jetleaf_data/') ?? false)
      ) {
        return value.isNullable
            ? '() => query<${value.displayName}>()'
            : '() async => (await query<${value.displayName}>())!';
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