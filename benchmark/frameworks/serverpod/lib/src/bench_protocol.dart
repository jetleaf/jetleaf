import 'package:serverpod/serverpod.dart';
import 'package:serverpod/src/generated/database/table_definition.dart';

class BenchProtocol extends SerializationManagerServer {
  @override
  String getModuleName() => 'bench';

  @override
  Table? getTableForType(Type t) => null;

  @override
  List<TableDefinition> getTargetTableDefinitions() => const [];

  @override
  T decode<T>(String data, [Type? t]) => throw UnimplementedError();

  @override
  String? getClassNameForObject(Object? data) => null;

  @override
  dynamic deserializeByClassName(Map<String, dynamic> data) => data;

  @override
  Map<String, dynamic> wrapWithClassName(Object? data) => {'data': data};
}
