// test/query/procedure_executor_test.dart

import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/query/procedure/procedure_method_executor.dart';

void main() {
  group('DefaultProcedureMethodExecutor', () {
    test('reports support and forwards arguments', () async {
      String? seenName;
      List<Object?>? seenPositional;
      Map<String, Object?>? seenNamed;

      final executor = DefaultProcedureMethodExecutor(
        (name, {parameters = const [], namedParameters = const {}}) async {
          seenName = name;
          seenPositional = parameters;
          seenNamed = namedParameters;
          return 42;
        },
      );

      expect(executor.supportsProcedures(), isTrue);
      final result = await executor.executeProcedure(
        'user_stats',
        parameters: [7],
        namedParameters: {'window': 30},
      );

      expect(result, 42);
      expect(seenName, 'user_stats');
      expect(seenPositional, [7]);
      expect(seenNamed, {'window': 30});
    });

    test('throws when procedures are not supported', () {
      final executor = DefaultProcedureMethodExecutor(
        (name, {parameters = const [], namedParameters = const {}}) async => null,
        supportsProcedures: false,
      );

      expect(executor.supportsProcedures(), isFalse);
      expect(
        () => executor.executeProcedure('user_stats'),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });
  });
}
