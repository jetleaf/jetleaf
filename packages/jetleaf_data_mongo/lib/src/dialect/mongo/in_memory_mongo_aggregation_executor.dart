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

import 'package:jetleaf_data/driver.dart';

import './mongo_aggregation_executor.dart';
import './mongo_document_support.dart';

/// {@template jetleaf_in_memory_mongo_aggregation_executor}
/// [MongoAggregationExecutor] that runs an aggregation pipeline in Dart over
/// the documents of a [DatabaseClient].
///
/// It is the default executor of [MongoTemplate], so aggregation works without
/// a MongoDB server and without a driver-specific executor. The pipeline is
/// applied to every document returned by
/// `DatabaseClient.findDocuments(collection, {})`, one stage at a time.
///
/// ### Supported stages
/// | Stage | Behaviour |
/// | --- | --- |
/// | `$match` | Full offline filter language of [documentMatchesFilter]. |
/// | `$sort` | `{ field: 1 \| -1 }`, dotted paths, stable tie-breaking by field order. |
/// | `$skip` / `$limit` | Integer counts; negative values are rejected. |
/// | `$project` | Inclusion, exclusion and computed fields. |
/// | `$unset` | Removes one field or a list of fields. |
/// | `$addFields` / `$set` | Adds or replaces computed fields. |
/// | `$group` | `_id` expression plus `$sum`, `$avg`, `$min`, `$max`, `$first`, `$last`, `$push`, `$addToSet` accumulators. |
/// | `$unwind` | Path shorthand or the `path`/`includeArrayIndex`/`preserveNullAndEmptyArrays` form. |
/// | `$count` | Collapses the pipeline to one document with the given field. |
/// | `$lookup` | Equality join or sub-pipeline against another collection of the same client. |
///
/// Any other stage throws [UnsupportedOperationException] naming the stage.
/// Expressions support field references (`$field`, `$$ROOT`), literals,
/// `$literal`, `$ifNull`, arithmetic, comparisons, `$concat`, `$toUpper`,
/// `$toLower`, `$size`, `$arrayElemAt` and `$cond`.
///
/// ### Notes
/// This executor is convenient and correct for modest data sets, but it
/// materializes the whole collection and runs every stage in Dart. Inject a
/// driver-backed [MongoAggregationExecutor] when the server should do the work
/// or the collection is large. Drivers that genuinely cannot aggregate can
/// still inject [UnsupportedMongoAggregationExecutor] to fail fast.
///
/// ### See Also
/// - [MongoAggregationExecutor]
/// - [UnsupportedMongoAggregationExecutor]
/// - `MongoTemplate`
/// {@endtemplate}
final class InMemoryMongoAggregationExecutor implements MongoAggregationExecutor {
  /// {@template jetleaf_in_memory_mongo_aggregation_executor_class}
  /// Reflective [Class] handle for [InMemoryMongoAggregationExecutor].
  ///
  /// It identifies the implementation to the Jetleaf runtime under
  /// [PackageNames.DATA].
  /// {@endtemplate}
  static final Class<InMemoryMongoAggregationExecutor> CLASS =
      Class<InMemoryMongoAggregationExecutor>(null, PackageNames.DATA);

  /// {@template jetleaf_in_memory_mongo_aggregation_executor_constructor}
  /// Creates a stateless in-memory aggregation executor.
  ///
  /// The executor keeps no state between calls, so a single `const` instance
  /// can be shared by every template.
  /// {@endtemplate}
  const InMemoryMongoAggregationExecutor();

  @override
  Future<List<Map<String, Object?>>> execute(
    String collection,
    List<Map<String, Object?>> pipeline,
    DatabaseClient client,
  ) async {
    final documents = await client.findDocuments(collection, const <String, Object?>{});
    return _runPipeline(
      [for (final document in documents) _copyDocument(document)],
      pipeline,
      client,
    );
  }

  /// Runs [pipeline] over [documents] one stage at a time.
  ///
  /// It is shared by [execute] and by `$lookup` sub-pipelines, so a nested
  /// pipeline supports exactly the stages of the outer one.
  Future<List<Map<String, Object?>>> _runPipeline(
    List<Map<String, Object?>> documents,
    List<Map<String, Object?>> pipeline,
    DatabaseClient client,
  ) async {
    var current = documents;
    for (final stage in pipeline) {
      if (stage.length != 1) {
        throw IllegalArgumentException('aggregation stage must have exactly one operator (got $stage)');
      }
      final entry = stage.entries.single;
      current = await _runStage(entry.key, entry.value, current, client);
    }
    return current;
  }

  /// Applies a single aggregation [stage] with its [specification].
  Future<List<Map<String, Object?>>> _runStage(
    String stage,
    Object? specification,
    List<Map<String, Object?>> documents,
    DatabaseClient client,
  ) async {
    switch (stage) {
      case r'$match':
        final filter = _asDocument(specification, stage);
        return [for (final document in documents) if (documentMatchesFilter(document, filter)) document];
      case r'$sort':
        return sortDocuments(documents, _asDocument(specification, stage));
      case r'$skip':
        final count = _count(specification, stage);
        return documents.skip(count).toList();
      case r'$limit':
        final count = _count(specification, stage);
        return documents.take(count).toList();
      case r'$project':
        return _project(documents, _asDocument(specification, stage));
      case r'$unset':
        return _unset(documents, specification);
      case r'$addFields':
      case r'$set':
        final fields = _asDocument(specification, stage);
        return [
          for (final document in documents)
            _withFields(document, fields),
        ];
      case r'$group':
        return _group(documents, _asDocument(specification, stage));
      case r'$unwind':
        return _unwind(documents, specification);
      case r'$count':
        if (specification is! String || specification.isEmpty) {
          throw IllegalArgumentException('\$count: expected a field name (got $specification)');
        }
        if (documents.isEmpty) return const [];
        return [
          {specification: documents.length},
        ];
      case r'$lookup':
        return _lookup(documents, _asDocument(specification, stage), client);
      default:
        throw UnsupportedOperationException(
          'InMemoryMongoAggregationExecutor does not support the aggregation stage "$stage": '
          'inject a driver-backed MongoAggregationExecutor for it.',
        );
    }
  }

  /// Implements `$project` for inclusion, exclusion and computed fields.
  List<Map<String, Object?>> _project(List<Map<String, Object?>> documents, Map<String, Object?> projection) {
    final hasInclusion = projection.entries.any((entry) => entry.key != '_id' && _isInclusion(entry.value));
    final hasExclusion = projection.entries.any((entry) => entry.key != '_id' && _isExclusion(entry.value));
    if (hasInclusion && hasExclusion) {
      throw IllegalArgumentException('\$project: cannot mix inclusion and exclusion (except for _id) in $projection');
    }

    return [
      for (final document in documents)
        if (hasInclusion) _projectInclusion(document, projection) else _projectExclusion(document, projection),
    ];
  }

  /// Builds an inclusion projection, honouring `_id` defaults.
  Map<String, Object?> _projectInclusion(Map<String, Object?> document, Map<String, Object?> projection) {
    final output = <String, Object?>{};
    if (projection['_id'] != 0 && !projection.containsKey('_id')) {
      output['_id'] = document['_id'];
    }
    for (final entry in projection.entries) {
      if (_isInclusion(entry.value)) {
        output[entry.key] = readDocumentPath(document, entry.key);
      } else if (_isExclusion(entry.value)) {
        continue;
      } else {
        output[entry.key] = _evaluate(entry.value, document);
      }
    }
    return output;
  }

  /// Builds an exclusion projection.
  Map<String, Object?> _projectExclusion(Map<String, Object?> document, Map<String, Object?> projection) {
    final output = _copyDocument(document);
    for (final entry in projection.entries) {
      if (_isExclusion(entry.value)) {
        removeDocumentPath(output, entry.key);
      } else if (!_isInclusion(entry.value)) {
        output[entry.key] = _evaluate(entry.value, document);
      }
    }
    return output;
  }

  /// Implements `$unset` with a field name or a list of field names.
  List<Map<String, Object?>> _unset(List<Map<String, Object?>> documents, Object? specification) {
    final fields = switch (specification) {
      String field => [field],
      List values => [for (final value in values) value.toString()],
      _ => throw IllegalArgumentException('\$unset: expected a field name or list (got $specification)'),
    };

    return [
      for (final document in documents)
        () {
          final copy = _copyDocument(document);
          for (final field in fields) {
            removeDocumentPath(copy, field);
          }
          return copy;
        }(),
    ];
  }

  /// Returns a copy of [document] with [fields] added or replaced.
  Map<String, Object?> _withFields(Map<String, Object?> document, Map<String, Object?> fields) {
    final output = _copyDocument(document);
    for (final entry in fields.entries) {
      writeDocumentPath(output, entry.key, _evaluate(entry.value, document));
    }
    return output;
  }

  /// Implements `$group` with the common accumulator operators.
  List<Map<String, Object?>> _group(List<Map<String, Object?>> documents, Map<String, Object?> specification) {
    if (!specification.containsKey('_id')) {
      throw IllegalArgumentException('\$group: specification must contain "_id" (got $specification)');
    }

    final groups = <String, _GroupState>{};
    for (final document in documents) {
      final id = _evaluate(specification['_id'], document);
      final key = _valueKey(id);
      final state = groups.putIfAbsent(key, () => _GroupState(id, this));
      state.add(document, specification);
    }
    return [for (final state in groups.values) state.build(specification)];
  }

  /// Implements `$unwind` for the shorthand and the option-document form.
  List<Map<String, Object?>> _unwind(List<Map<String, Object?>> documents, Object? specification) {
    String path;
    String? includeArrayIndex;
    var preserve = false;
    if (specification is String) {
      path = specification;
    } else {
      final options = _asDocument(specification, r'$unwind');
      path = options['path']?.toString() ?? '';
      includeArrayIndex = options['includeArrayIndex']?.toString();
      preserve = options['preserveNullAndEmptyArrays'] == true;
    }
    if (path.isEmpty) {
      throw IllegalArgumentException('\$unwind: a path is required (got $specification)');
    }
    final field = path.startsWith(r'$') ? path.substring(1) : path;

    final output = <Map<String, Object?>>[];
    for (final document in documents) {
      final value = readDocumentPath(document, field);
      if (value is List && value.isNotEmpty) {
        for (var index = 0; index < value.length; index++) {
          final item = _copyDocument(document);
          writeDocumentPath(item, field, value[index]);
          if (includeArrayIndex != null) writeDocumentPath(item, includeArrayIndex, index);
          output.add(item);
        }
      } else if (value is List) {
        if (preserve) {
          final item = _copyDocument(document);
          if (includeArrayIndex != null) writeDocumentPath(item, includeArrayIndex, null);
          output.add(item);
        }
      } else if (value == null) {
        if (preserve) {
          final item = _copyDocument(document);
          if (includeArrayIndex != null) writeDocumentPath(item, includeArrayIndex, null);
          output.add(item);
        }
      } else {
        final item = _copyDocument(document);
        writeDocumentPath(item, field, value);
        if (includeArrayIndex != null) writeDocumentPath(item, includeArrayIndex, null);
        output.add(item);
      }
    }
    return output;
  }

  /// Implements `$lookup` for equality joins and sub-pipelines.
  Future<List<Map<String, Object?>>> _lookup(
    List<Map<String, Object?>> documents,
    Map<String, Object?> specification,
    DatabaseClient client,
  ) async {
    final from = specification['from'];
    final as = specification['as'];
    if (from is! String || as is! String) {
      throw IllegalArgumentException('\$lookup: "from" and "as" must be strings (got $specification)');
    }

    final foreign = [
      for (final document in await client.findDocuments(from, const <String, Object?>{}))
        _copyDocument(document),
    ];

    final localField = specification['localField']?.toString();
    final foreignField = specification['foreignField']?.toString();
    final pipeline = specification['pipeline'];
    if (pipeline != null && (localField != null || foreignField != null)) {
      throw IllegalArgumentException('\$lookup: use localField/foreignField or pipeline, not both (got $specification)');
    }

    if (pipeline != null) {
      if (pipeline is! List) {
        throw IllegalArgumentException('\$lookup: "pipeline" must be a list (got $pipeline)');
      }
      final joined = await _runPipeline(
        foreign,
        [for (final stage in pipeline) _asDocument(stage, r'$lookup pipeline')],
        client,
      );
      return [
        for (final document in documents)
          () {
            final output = _copyDocument(document);
            output[as] = [for (final row in joined) _copyDocument(row)];
            return output;
          }(),
      ];
    }

    if (localField == null || foreignField == null) {
      throw IllegalArgumentException(
        '\$lookup: requires both localField and foreignField, or pipeline (got $specification)',
      );
    }

    return [
      for (final document in documents)
        () {
          final localValue = readDocumentPath(document, localField);
          final output = _copyDocument(document);
          output[as] = [
            for (final row in foreign)
              if (_joinMatches(readDocumentPath(row, foreignField), localValue)) _copyDocument(row),
          ];
          return output;
        }(),
    ];
  }

  /// Matches a foreign value against a local value with MongoDB's array rules.
  bool _joinMatches(Object? foreignValue, Object? localValue) {
    if (foreignValue is List) return foreignValue.contains(localValue);
    if (localValue is List) return localValue.contains(foreignValue);
    return foreignValue == localValue;
  }

  /// Evaluates an aggregation expression against [document].
  Object? _evaluate(Object? expression, Map<String, Object?> document) {
    if (expression is String) {
      if (expression == r'$$ROOT' || expression == r'$$CURRENT') return _copyDocument(document);
      if (expression.startsWith(r'$$')) return null;
      if (expression.startsWith(r'$')) return readDocumentPath(document, expression.substring(1));
      return expression;
    }

    if (expression is Map) {
      final map = Map<String, Object?>.from(expression);
      if (map.length == 1) {
        final entry = map.entries.single;
        if (entry.key.startsWith(r'$')) {
          return _evaluateOperator(entry.key, entry.value, document);
        }
      }
      return {
        for (final entry in map.entries) entry.key: _evaluate(entry.value, document),
      };
    }

    if (expression is List) {
      return [for (final item in expression) _evaluate(item, document)];
    }

    return expression;
  }

  /// Evaluates one expression operator.
  Object? _evaluateOperator(String operator, Object? operand, Map<String, Object?> document) {
    switch (operator) {
      case r'$literal':
        return operand;
      case r'$ifNull':
        final values = _operands(operand, operator);
        final value = _evaluate(values[0], document);
        return value ?? _evaluate(values[1], document);
      case r'$add':
        return _operands(operand, operator).fold<num>(
          0,
          (total, value) => total + _asNumber(_evaluate(value, document), operator),
        );
      case r'$subtract':
        final values = _operands(operand, operator);
        return _asNumber(_evaluate(values[0], document), operator) -
            _asNumber(_evaluate(values[1], document), operator);
      case r'$multiply':
        return _operands(operand, operator).fold<num>(
          1,
          (total, value) => total * _asNumber(_evaluate(value, document), operator),
        );
      case r'$divide':
        final values = _operands(operand, operator);
        return _asNumber(_evaluate(values[0], document), operator) /
            _asNumber(_evaluate(values[1], document), operator);
      case r'$mod':
        final values = _operands(operand, operator);
        return _asNumber(_evaluate(values[0], document), operator) %
            _asNumber(_evaluate(values[1], document), operator);
      case r'$concat':
        return _operands(operand, operator).map((value) => _evaluate(value, document)?.toString() ?? '').join();
      case r'$toUpper':
        return _evaluate(operand, document)?.toString().toUpperCase();
      case r'$toLower':
        return _evaluate(operand, document)?.toString().toLowerCase();
      case r'$size':
        final value = _evaluate(operand, document);
        if (value is! List) {
          throw IllegalArgumentException('\$size: expected an array (got $value)');
        }
        return value.length;
      case r'$arrayElemAt':
        final values = _operands(operand, operator);
        final list = _evaluate(values[0], document);
        final index = _asNumber(_evaluate(values[1], document), operator).toInt();
        if (list is! List) {
          throw IllegalArgumentException('\$arrayElemAt: expected an array (got $list)');
        }
        final resolved = index < 0 ? list.length + index : index;
        return resolved < 0 || resolved >= list.length ? null : list[resolved];
      case r'$eq':
        final values = _operands(operand, operator);
        return _evaluate(values[0], document) == _evaluate(values[1], document);
      case r'$ne':
        final values = _operands(operand, operator);
        return _evaluate(values[0], document) != _evaluate(values[1], document);
      case r'$gt':
      case r'$gte':
      case r'$lt':
      case r'$lte':
        final values = _operands(operand, operator);
        final comparison = compareDocumentValues(
          _evaluate(values[0], document),
          _evaluate(values[1], document),
        );
        return switch (operator) {
          r'$gt' => comparison > 0,
          r'$gte' => comparison >= 0,
          r'$lt' => comparison < 0,
          _ => comparison <= 0,
        };
      case r'$in':
        final values = _operands(operand, operator);
        final needle = _evaluate(values[0], document);
        final haystack = _evaluate(values[1], document);
        if (haystack is! List) {
          throw IllegalArgumentException('\$in: expected an array as the second operand (got $haystack)');
        }
        return haystack.contains(needle);
      case r'$cond':
        if (operand is List) {
          final values = _operands(operand, operator);
          return _evaluate(values[0], document) == true
              ? _evaluate(values[1], document)
              : _evaluate(values[2], document);
        }
        final options = _asDocument(operand, operator);
        return _evaluate(options['if'], document) == true
            ? _evaluate(options['then'], document)
            : _evaluate(options['else'], document);
      case r'$sum':
        if (operand is List) {
          return operand.fold<num>(0, (total, value) => total + _asNumber(_evaluate(value, document), operator));
        }
        return _asNumber(_evaluate(operand, document), operator);
      case r'$avg':
        final values = operand is List ? operand : [operand];
        final numbers = [for (final value in values) _asNumber(_evaluate(value, document), operator)];
        return numbers.isEmpty ? null : numbers.fold<num>(0, (total, value) => total + value) / numbers.length;
      default:
        throw UnsupportedOperationException(
          'InMemoryMongoAggregationExecutor does not support the expression operator "$operator".',
        );
    }
  }

  /// Normalizes an operator operand into a list.
  List<Object?> _operands(Object? operand, String operator) {
    if (operand is List) return operand;
    throw IllegalArgumentException('$operator: expected a list of operands (got $operand)');
  }

  /// Reads [value] as a number for an arithmetic operator.
  num _asNumber(Object? value, String operator) {
    if (value is num) return value;
    throw IllegalArgumentException('$operator: expected a number (got $value)');
  }

  /// Reads [value] as a document for a stage that requires one.
  Map<String, Object?> _asDocument(Object? value, String stage) {
    if (value is Map<String, Object?>) return value;
    if (value is Map) return Map<String, Object?>.from(value);
    throw IllegalArgumentException('$stage: expected a document (got $value)');
  }

  /// Reads a non-negative stage count.
  int _count(Object? value, String stage) {
    if (value is! int || value < 0) {
      throw IllegalArgumentException('$stage: expected a non-negative integer (got $value)');
    }
    return value;
  }

  /// Reports whether [value] is an inclusion marker (`1` or `true`).
  bool _isInclusion(Object? value) => value == 1 || value == true;

  /// Reports whether [value] is an exclusion marker (`0` or `false`).
  bool _isExclusion(Object? value) => value == 0 || value == false;

  /// Returns a deep copy of [document].
  Map<String, Object?> _copyDocument(Map<String, Object?> document) => {
    for (final entry in document.entries) entry.key: _copyValue(entry.value),
  };

  /// Copies maps and lists recursively; other values are returned as is.
  Object? _copyValue(Object? value) {
    if (value is Map) {
      return {for (final entry in value.entries) entry.key: _copyValue(entry.value)};
    }
    if (value is List) return [for (final item in value) _copyValue(item)];
    return value;
  }

  /// Returns a stable key for a grouped value.
  String _valueKey(Object? value) => value is Map || value is List ? value.toString() : '${value.runtimeType}:$value';
}

/// Mutable accumulator state for one `$group` bucket.
final class _GroupState {
  /// The evaluated `_id` of the bucket.
  final Object? id;

  /// The executor used to evaluate accumulator expressions.
  final InMemoryMongoAggregationExecutor _executor;

  /// Per-field accumulator values, keyed by output field name.
  final Map<String, Object?> values = {};

  /// Per-field running counts for `$avg`.
  final Map<String, int> counts = {};

  /// Per-field collected values for `$push` and `$addToSet`.
  final Map<String, List<Object?>> collected = {};

  _GroupState(this.id, this._executor);

  /// Folds [document] into the bucket for every accumulator in [specification].
  void add(Map<String, Object?> document, Map<String, Object?> specification) {
    for (final entry in specification.entries) {
      if (entry.key == '_id') continue;
      final accumulator = entry.value;
      if (accumulator is! Map || accumulator.length != 1) {
        throw IllegalArgumentException(
          '\$group: accumulator "${entry.key}" must be a single-operator document (got $accumulator)',
        );
      }
      final operator = accumulator.keys.single;
      final expression = accumulator.values.single;
      final value = _executor._evaluate(expression, document);

      switch (operator) {
        case r'$sum':
          final current = values[entry.key];
          values[entry.key] = (current is num ? current : 0) + (value is num ? value : 0);
        case r'$count':
          values[entry.key] = ((values[entry.key] as num?) ?? 0) + 1;
        case r'$avg':
          final current = values[entry.key];
          final total = (current is num ? current : 0) + (value is num ? value : 0);
          values[entry.key] = total;
          counts[entry.key] = (counts[entry.key] ?? 0) + 1;
        case r'$min':
          if (!values.containsKey(entry.key) || compareDocumentValues(value, values[entry.key]) < 0) {
            values[entry.key] = value;
          }
        case r'$max':
          if (!values.containsKey(entry.key) || compareDocumentValues(value, values[entry.key]) > 0) {
            values[entry.key] = value;
          }
        case r'$first':
          values.putIfAbsent(entry.key, () => value);
        case r'$last':
          values[entry.key] = value;
        case r'$push':
          collected.putIfAbsent(entry.key, () => []).add(value);
        case r'$addToSet':
          final list = collected.putIfAbsent(entry.key, () => []);
          if (!list.any((item) => item == value)) list.add(value);
        default:
          throw UnsupportedOperationException(
            'InMemoryMongoAggregationExecutor does not support the accumulator "$operator".',
          );
      }
    }
  }

  /// Produces the output document for this bucket.
  Map<String, Object?> build(Map<String, Object?> specification) {
    final output = <String, Object?>{'_id': id};
    for (final entry in specification.entries) {
      if (entry.key == '_id') continue;
      final accumulator = entry.value as Map;
      final operator = accumulator.keys.single;
      if (operator == r'$avg') {
        final count = counts[entry.key] ?? 0;
        output[entry.key] = count == 0 ? null : (values[entry.key] as num) / count;
      } else if (operator == r'$push' || operator == r'$addToSet') {
        output[entry.key] = collected[entry.key] ?? <Object?>[];
      } else {
        output[entry.key] = values[entry.key];
      }
    }
    return output;
  }
}
