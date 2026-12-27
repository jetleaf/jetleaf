// test/_plugin/repository_stream_emitter_test.dart
//
// Unit coverage for the emitter's Stream-returning method output. It builds a
// contract model directly, so no analyzer or sample app is needed.

import 'package:jetleaf_data/_plugin/contract/repository_contract_model.dart';
import 'package:jetleaf_data/_plugin/contract/symbol_id.dart';
import 'package:jetleaf_data/_plugin/contract/type_ref.dart';
import 'package:jetleaf_data/_plugin/emitter/default_repository_source_emitter.dart';
import 'package:test/test.dart';

TypeRef _type(String name, {List<TypeRef> arguments = const [], String? libraryUri}) =>
    TypeRef(
      kind: TypeRefKind.interfaceType,
      name: name,
      arguments: arguments,
      libraryUri: libraryUri ?? 'package:fixture/$name.dart',
    );

RepositoryMethodModel _streamMethod(String name) => RepositoryMethodModel(
      method: SymbolId(libraryUri: 'package:fixture/user_repository.dart', name: name),
      name: name,
      returnType: _type('Stream', arguments: [_type('User')], libraryUri: 'dart:async'),
      isAbstract: true,
      isGetter: false,
      isSetter: false,
      isOperator: false,
      isStatic: false,
      hasTypeParameters: false,
      typeParametersSource: '',
      typeParameterNames: const [],
      parameters: const [],
      query: const RepositoryQueryMetadata(),
    );

RepositoryContractModel _contract(List<RepositoryMethodModel> methods) => RepositoryContractModel(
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
      fragments: const [],
      isPrimary: false,
      isLazy: false,
    );

void main() {
  test('a Stream method consumes queryStream instead of queryIterable', () {
    final emission = const DefaultRepositorySourceEmitter().emit(
      model: _contract([_streamMethod('findByActiveTrue')]),
      implementationLibraryUri: 'package:fixture/user_repository.jetleaf.dart',
    );

    expect(emission.isValid, isTrue, reason: emission.diagnostics.join('\n'));
    final source = emission.source!;
    expect(source, contains('queryStream<User>()'));
    expect(source, isNot(contains('queryIterable<User>()')));
    expect(source, contains('when<Stream<User>>('));
    expect(source, contains('yield* stream;'));
  });
}
