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

/// {@template jetleaf_data_query_library}
/// 🔍 **Jetleaf Query Derivation & Binding Library**
///
/// The method-name query derivation parser, criteria AST and parameter binding
/// infrastructure:
/// - **Derivation**: [PartTree], [PartSubject], [Criterion], [PartCriterion]
///   and [CompositeCriterion] parse a method name into a predicate tree.
/// - **Parts**: [Part] and [PartOperator] describe one parsed condition.
/// - **Criteria**: [QueryCriteria] and [QueryType] classify the final query.
/// - **Execution**: [QueryMethod], [QueryExecution] and [ReturnKind] describe
///   how a repository method is executed and what it returns.
/// - **Binding**: [ParameterBinder] and [BoundParameters] bind method
///   arguments to the derived or declared query.
/// - **Examples and specifications**: [Example], [ExampleMatcher],
///   [ExamplePredicate], [Specification] and [SpecificationPredicate].
/// - **Locking and procedures**: [LockModeType] and the procedure method
///   executor.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/query.dart';
///
/// final tree = PartTree.parse('findTop5ByActiveTrueOrderByCreatedAtDesc', metadata: userMetadata);
/// ```
/// {@endtemplate}
library;

export './src/query/jql/jql_ast.dart';
export './src/query/jql/jql_parser.dart';
export './src/query/jql/jql_tokenizer.dart';
export './src/query/jql/jql_translator.dart';
export './src/query/parameter_binder.dart';
export './src/query/example/default_example_matcher.dart';
export './src/query/example/example.dart';
export './src/query/example/example_matcher.dart';
export './src/query/example/example_predicate.dart';
export './src/query/example/example_predicate_builder.dart';
export './src/query/lock_mode.dart';
export './src/query/part.dart';
export './src/query/specification/abstract_specification.dart';
export './src/query/specification/default_specification.dart';
export './src/query/specification/specification.dart';
export './src/query/specification/specification_predicate.dart';
export './src/query/procedure/procedure_method_executor.dart';
export './src/query/part_tree.dart';
export './src/query/query_criteria.dart';
export './src/query/query_method.dart';