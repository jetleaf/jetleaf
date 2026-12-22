// sample_projects/data_app_mongo/lib/support/recording_aggregation_executor.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

import './recording_document_client.dart';

/// A deterministic in-memory [MongoAggregationExecutor] for the parity app.
///
/// It records every rendered pipeline in the client's [OperationRecorder] and
/// executes a useful subset of the aggregation language against the client's
/// in-memory collections:
/// `$match`, `$sort`, `$skip`, `$limit`, `$project`, `$unwind`, `$group`,
/// `$count`, `$addFields` and `$lookup` (equality form).
final class RecordingAggregationExecutor implements MongoAggregationExecutor {
  const RecordingAggregationExecutor();

  @override
  Future<List<Map<String, Object?>>> execute(
    String collection,
    List<Map<String, Object?>> pipeline,
    DatabaseClient client,
  ) async {
    if (client is! RecordingDocumentClient) {
      throw UnsupportedOperationException('RecordingAggregationExecutor needs a RecordingDocumentClient');
    }

    client.recorder.record(RecordedOperation('aggregate', collection, extra: [pipeline]));

    var documents = [
      for (final document in client.collections[collection] ?? <Map<String, Object?>>[])
        Map<String, Object?>.from(document),
    ];

    for (final stage in pipeline) {
      if (stage.isEmpty) continue;
      final name = stage.keys.first;
      final specification = stage.values.first;

      switch (name) {
        case r'$match':
          final filter = Map<String, Object?>.from(specification as Map);
          documents = [
            for (final document in documents)
              if (client.matches(document, filter)) document,
          ];
        case r'$sort':
          final sort = Map<String, Object?>.from(specification as Map);
          documents.sort((left, right) {
            for (final entry in sort.entries) {
              final direction = entry.value == -1 ? -1 : 1;
              final comparison = client.compareValues(
                client.readPath(left, entry.key),
                client.readPath(right, entry.key),
              );
              if (comparison != 0) return direction < 0 ? -comparison : comparison;
            }
            return 0;
          });
        case r'$skip':
          documents = documents.skip(specification as int).toList();
        case r'$limit':
          documents = documents.take(specification as int).toList();
        case r'$count':
          documents = [
            {'count': documents.length},
          ];
        case r'$project':
          final projection = Map<String, Object?>.from(specification as Map);
          final includes = projection.entries.any((entry) => entry.value == 1);
          documents = [
            for (final document in documents)
              includes
                  ? {
                      for (final entry in projection.entries)
                        if (entry.value == 1) entry.key: client.readPath(document, entry.key),
                    }
                  : {
                      for (final entry in document.entries)
                        if (projection[entry.key] != 0) entry.key: entry.value,
                    },
          ];
        case r'$unwind':
          final path = specification is String
              ? specification
              : (Map<String, Object?>.from(specification as Map)['path'] as String);
          final field = path.startsWith(r'$') ? path.substring(1) : path;
          final preserve = specification is Map && specification['preserveNullAndEmptyArrays'] == true;
          final unwound = <Map<String, Object?>>[];
          for (final document in documents) {
            final value = client.readPath(document, field);
            if (value is List && value.isNotEmpty) {
              for (final item in value) {
                final copy = Map<String, Object?>.from(document);
                client.writePath(copy, field, item);
                unwound.add(copy);
              }
            } else if (preserve) {
              unwound.add(document);
            }
          }
          documents = unwound;
        case r'$group':
          documents = _group(client, documents, Map<String, Object?>.from(specification as Map));
        case r'$addFields':
        case r'$set':
          final fields = Map<String, Object?>.from(specification as Map);
          for (final document in documents) {
            fields.forEach((field, expression) {
              client.writePath(document, field, _evaluate(document, expression));
            });
          }
        case r'$lookup':
          final specificationMap = Map<String, Object?>.from(specification as Map);
          final from = specificationMap['from'] as String;
          final as = specificationMap['as'] as String;
          final localField = specificationMap['localField'] as String?;
          final foreignField = specificationMap['foreignField'] as String?;
          final foreign = client.collections[from] ?? <Map<String, Object?>>[];
          for (final document in documents) {
            final local = localField == null ? null : client.readPath(document, localField);
            client.writePath(document, as, [
              for (final candidate in foreign)
                if (foreignField == null || client.readPath(candidate, foreignField) == local)
                  Map<String, Object?>.from(candidate),
            ]);
          }
        default:
          throw UnsupportedOperationException('RecordingAggregationExecutor does not implement $name');
      }
    }

    return documents;
  }

  List<Map<String, Object?>> _group(
    RecordingDocumentClient client,
    List<Map<String, Object?>> documents,
    Map<String, Object?> specification,
  ) {
    final idExpression = specification['_id'];
    final accumulators = {
      for (final entry in specification.entries)
        if (entry.key != '_id') entry.key: Map<String, Object?>.from(entry.value as Map),
    };

    final groups = <Object?, List<Map<String, Object?>>>{};
    for (final document in documents) {
      final key = _evaluate(document, idExpression);
      groups.putIfAbsent(key, () => []).add(document);
    }

    final output = <Map<String, Object?>>[];
    for (final entry in groups.entries) {
      final result = <String, Object?>{'_id': entry.key};
      for (final accumulator in accumulators.entries) {
        final operator = accumulator.value.keys.first;
        final argument = accumulator.value.values.first;
        result[accumulator.key] = switch (operator) {
          r'$sum' => entry.value.fold<num>(0, (sum, document) => sum + (_evaluate(document, argument) as num? ?? 0)),
          r'$count' => entry.value.length,
          r'$avg' => () {
              final values = [for (final document in entry.value) _evaluate(document, argument)].whereType<num>().toList();
              return values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;
            }(),
          r'$min' => () {
              final values = [for (final document in entry.value) _evaluate(document, argument)].whereType<Object>().toList();
              return values.isEmpty ? null : values.reduce((a, b) => client.compareValues(a, b) <= 0 ? a : b);
            }(),
          r'$max' => () {
              final values = [for (final document in entry.value) _evaluate(document, argument)].whereType<Object>().toList();
              return values.isEmpty ? null : values.reduce((a, b) => client.compareValues(a, b) >= 0 ? a : b);
            }(),
          r'$push' => [for (final document in entry.value) _evaluate(document, argument)],
          r'$addToSet' => {for (final document in entry.value) _evaluate(document, argument)}.toList(),
          r'$first' => entry.value.isEmpty ? null : _evaluate(entry.value.first, argument),
          r'$last' => entry.value.isEmpty ? null : _evaluate(entry.value.last, argument),
          _ => throw UnsupportedOperationException('RecordingAggregationExecutor does not implement $operator'),
        };
      }
      output.add(result);
    }

    return output;
  }

  Object? _evaluate(Map<String, Object?> document, Object? expression) {
    if (expression is String && expression.startsWith(r'$')) {
      Object? current = document;
      for (final segment in expression.substring(1).split('.')) {
        if (current is Map) {
          current = current[segment];
        } else {
          return null;
        }
      }
      return current;
    }
    if (expression is Map && expression.isNotEmpty) {
      final entry = expression.entries.first;
      final argument = entry.value;
      switch (entry.key) {
        case r'$toUpper':
          return _evaluate(document, argument)?.toString().toUpperCase();
        case r'$toLower':
          return _evaluate(document, argument)?.toString().toLowerCase();
        case r'$add':
          return [for (final part in argument as List) (_evaluate(document, part) as num?) ?? 0]
              .fold<num>(0, (sum, value) => sum + value);
        case r'$concat':
          return [for (final part in argument as List) _evaluate(document, part)?.toString() ?? ''].join();
        case r'$literal':
          return argument;
        default:
          return expression;
      }
    }
    return expression;
  }
}