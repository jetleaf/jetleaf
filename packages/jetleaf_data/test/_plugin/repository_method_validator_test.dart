// test/_plugin/repository_method_validator_test.dart

import 'package:test/test.dart';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/_plugin/contract/repository_contract_model.dart';
import 'package:jetleaf_data/_plugin/contract/repository_diagnostic.dart';
import 'package:jetleaf_data/_plugin/contract/symbol_id.dart';
import 'package:jetleaf_data/_plugin/contract/type_ref.dart';
import 'package:jetleaf_data/_plugin/validator/default_repository_method_validator.dart';

EntityMetadata<Object> _userMetadata() => EntityMetadata<Object>(
      entityClass: Class<Object>(),
      entityType: Object,
      simpleName: 'User',
      tableName: 'users',
      columns: const [
        ColumnMetadata(name: 'id', property: 'id', fieldType: int, isId: true),
        ColumnMetadata(name: 'email_address', property: 'email', fieldType: String),
        ColumnMetadata(name: 'is_active', property: 'active', fieldType: bool),
      ],
      relationships: const [],
      indexes: const [],
      fields: const {},
    );

TypeRef _type(String name) => TypeRef(
      kind: TypeRefKind.interfaceType,
      name: name,
      libraryUri: 'package:fixture/user.dart',
    );

RepositoryParameterModel _parameter(String name, TypeRef type) =>
    RepositoryParameterModel(
      name: name,
      type: type,
      isNamed: false,
      isRequired: true,
      isOptional: false,
      hasDefaultValue: false,
    );

RepositoryMethodModel _method(
  String name, {
  List<RepositoryParameterModel> parameters = const [],
  TypeRef? returnType,
  bool isGetter = false,
  bool isSetter = false,
}) =>
    RepositoryMethodModel(
      method: SymbolId(libraryUri: 'package:fixture/user_repository.dart', name: name),
      name: name,
      returnType: returnType ?? _type('Future<void>'),
      isAbstract: true,
      isGetter: isGetter,
      isSetter: isSetter,
      isOperator: false,
      isStatic: false,
      hasTypeParameters: false,
      typeParametersSource: '',
      typeParameterNames: const [],
      parameters: parameters,
      query: const RepositoryQueryMetadata(),
    );

RepositoryContractModel _contract({
  List<RepositoryMethodModel> methods = const [],
  List<RepositoryFragmentModel> fragments = const [],
}) =>
    RepositoryContractModel(
      contract: SymbolId(libraryUri: 'package:fixture/user_repository.dart', name: 'UserRepository'),
      entityType: _type('User'),
      idType: _type('String'),
      baseKind: RepositoryBaseKind.jetleafRepository,
      contractRoots: const [],
      podName: 'userRepository',
      isAbstract: true,
      canExtend: false,
      canImplement: true,
      hasNoArgConstructor: true,
      hasTypeParameters: false,
      methods: methods,
      constructors: const [],
      fragments: fragments,
      isPrimary: false,
      isLazy: false,
    );

List<RepositoryDiagnostic> _validate(RepositoryContractModel model) {
  final metadata = _userMetadata();
  return [
    for (final validation in const DefaultRepositoryMethodValidator().validate(
      model: model,
      entityMetadata: metadata,
      metadataResolver: (_) => metadata,
    ))
      ...validation.diagnostics,
  ];
}

void main() {
  group('DefaultRepositoryMethodValidator', () {
    test('accepts a valid derived query', () {
      final diagnostics = _validate(
        _contract(methods: [_method('findByActiveTrue')]),
      );

      expect(diagnostics, isEmpty);
    });

    test('accepts a dynamic projection parameter', () {
      final diagnostics = _validate(
        _contract(
          methods: [
            _method(
              'findByActiveTrue',
              parameters: [_parameter('projection', _type('Class'))],
            ),
          ],
        ),
      );

      expect(diagnostics, isEmpty);
    });

    test('accepts Pageable and Sort parameters', () {
      final diagnostics = _validate(
        _contract(
          methods: [
            _method(
              'findByActiveTrue',
              parameters: [
                _parameter('pageable', _type('Pageable')),
                _parameter('sort', _type('Sort')),
              ],
            ),
          ],
        ),
      );

      expect(diagnostics, isEmpty);
    });

    test('reports an arity mismatch', () {
      final diagnostics = _validate(
        _contract(methods: [_method('findByEmail')]),
      );

      expect(
        diagnostics.map((diagnostic) => diagnostic.code),
        contains(RepositoryDiagnosticCodes.DERIVED_QUERY_PARAMETER_MISMATCH),
      );
    });

    test('rejects an invalid derived query name', () {
      final diagnostics = _validate(
        _contract(methods: [_method('findByUnknown')]),
      );

      expect(
        diagnostics.map((diagnostic) => diagnostic.code),
        contains(RepositoryDiagnosticCodes.INVALID_DERIVED_QUERY),
      );
    });

    test('accepts an inherited fragment method duplicated across fragments', () {
      final search = _method('search');
      final diagnostics = _validate(
        _contract(
          fragments: [
            RepositoryFragmentModel(
              contract: SymbolId(libraryUri: 'package:fixture/a.dart', name: 'AFragment'),
              methods: [search],
            ),
            RepositoryFragmentModel(
              contract: SymbolId(libraryUri: 'package:fixture/b.dart', name: 'BFragment'),
              methods: [search],
            ),
          ],
        ),
      );

      expect(diagnostics, isEmpty);
    });

    test('reports same-name fragment members with different signatures', () {
      final diagnostics = _validate(
        _contract(
          fragments: [
            RepositoryFragmentModel(
              contract: SymbolId(libraryUri: 'package:fixture/a.dart', name: 'AFragment'),
              methods: [_method('label', returnType: _type('Future<String>'))],
            ),
            RepositoryFragmentModel(
              contract: SymbolId(libraryUri: 'package:fixture/b.dart', name: 'BFragment'),
              methods: [_method('label', returnType: _type('Future<int>'))],
            ),
          ],
        ),
      );

      expect(
        diagnostics.map((diagnostic) => diagnostic.code),
        contains(RepositoryDiagnosticCodes.FRAGMENT_METHOD_CONFLICT),
      );
    });

    test('accepts a getter and setter with the same property name', () {
      final diagnostics = _validate(
        _contract(
          fragments: [
            RepositoryFragmentModel(
              contract: SymbolId(libraryUri: 'package:fixture/a.dart', name: 'AFragment'),
              methods: [
                _method('auditor', returnType: _type('String?'), isGetter: true),
                _method(
                  'auditor',
                  isSetter: true,
                  parameters: [_parameter('value', _type('String?'))],
                ),
              ],
            ),
          ],
        ),
      );

      expect(diagnostics, isEmpty);
    });
  });
}
