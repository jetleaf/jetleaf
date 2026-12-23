// test/query/inheritance_metadata.dart
//
// Hand-built inheritance hierarchies for the SQL planning tests. Nothing here
// touches the runtime registry: the test dialect supplies the hierarchy
// explicitly, so the metadata is constructed directly from descriptors.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/annotation.dart';
import 'package:jetleaf_data/mapping.dart';

final class JoinedPaymentEntity {}

final class JoinedCardPaymentEntity {}

final class JoinedCashPaymentEntity {}

final class SingleAnimalEntity {}

final class SingleDogEntity {}

final class UnionVehicleEntity {}

final class UnionCarEntity {}

EntityMetadata<T> _metadata<T>({
  required Type entityType,
  required String simpleName,
  required String tableName,
  required List<ColumnMetadata> columns,
  InheritanceType? strategy,
  String? discriminatorColumn,
  String? discriminatorValue,
  Type? rootEntityType,
}) => EntityMetadata<T>(
  entityClass: Class<T>(null, PackageNames.DATA),
  entityType: entityType,
  simpleName: simpleName,
  tableName: tableName,
  columns: columns,
  relationships: const [],
  indexes: const [],
  fields: const {},
  inheritanceStrategy: strategy,
  discriminatorColumn: discriminatorColumn,
  discriminatorValue: discriminatorValue,
  rootEntityType: rootEntityType,
);

/// Joined hierarchy: `payments` <- `card_payments` and `cash_payments`.
///
/// The subclass metadata repeats the inherited columns, as the mapping layer
/// produces it, so the planner can tell ancestors from siblings.
List<EntityMetadata<dynamic>> joinedHierarchy() {
  final root = _metadata<JoinedPaymentEntity>(
    entityType: JoinedPaymentEntity,
    simpleName: 'JoinedPayment',
    tableName: 'payments',
    columns: const [
      ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
      ColumnMetadata(
        name: 'payment_reference',
        property: 'reference',
        fieldType: String,
      ),
    ],
    strategy: InheritanceType.joined,
    discriminatorColumn: 'dtype',
    discriminatorValue: 'JoinedPayment',
  );

  final card = _metadata<JoinedCardPaymentEntity>(
    entityType: JoinedCardPaymentEntity,
    simpleName: 'JoinedCardPayment',
    tableName: 'card_payments',
    columns: const [
      ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
      ColumnMetadata(
        name: 'payment_reference',
        property: 'reference',
        fieldType: String,
      ),
      ColumnMetadata(
        name: 'card_number',
        property: 'cardNumber',
        fieldType: String,
      ),
    ],
    strategy: InheritanceType.joined,
    discriminatorColumn: 'dtype',
    discriminatorValue: 'JoinedCardPayment',
    rootEntityType: JoinedPaymentEntity,
  );

  final cash = _metadata<JoinedCashPaymentEntity>(
    entityType: JoinedCashPaymentEntity,
    simpleName: 'JoinedCashPayment',
    tableName: 'cash_payments',
    columns: const [
      ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
      ColumnMetadata(
        name: 'payment_reference',
        property: 'reference',
        fieldType: String,
      ),
      ColumnMetadata(
        name: 'cash_amount',
        property: 'cashAmount',
        fieldType: int,
      ),
    ],
    strategy: InheritanceType.joined,
    discriminatorColumn: 'dtype',
    discriminatorValue: 'JoinedCashPayment',
    rootEntityType: JoinedPaymentEntity,
  );

  return [root, card, cash];
}

/// Single-table hierarchy: both classes map to `animals`.
List<EntityMetadata<dynamic>> singleTableHierarchy() {
  final root = _metadata<SingleAnimalEntity>(
    entityType: SingleAnimalEntity,
    simpleName: 'SingleAnimal',
    tableName: 'animals',
    columns: const [
      ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
      ColumnMetadata(name: 'species', property: 'species', fieldType: String),
    ],
    strategy: InheritanceType.singleTable,
    discriminatorColumn: 'dtype',
    discriminatorValue: 'SingleAnimal',
  );

  final dog = _metadata<SingleDogEntity>(
    entityType: SingleDogEntity,
    simpleName: 'SingleDog',
    tableName: 'animals',
    columns: const [
      ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
      ColumnMetadata(name: 'species', property: 'species', fieldType: String),
      ColumnMetadata(name: 'breed', property: 'breed', fieldType: String),
    ],
    strategy: InheritanceType.singleTable,
    discriminatorColumn: 'dtype',
    discriminatorValue: 'SingleDog',
    rootEntityType: SingleAnimalEntity,
  );

  return [root, dog];
}

/// Table-per-class hierarchy: `vehicles` and `cars`, both complete tables.
List<EntityMetadata<dynamic>> tablePerClassHierarchy() {
  final root = _metadata<UnionVehicleEntity>(
    entityType: UnionVehicleEntity,
    simpleName: 'UnionVehicle',
    tableName: 'vehicles',
    columns: const [
      ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
      ColumnMetadata(
        name: 'vehicle_label',
        property: 'label',
        fieldType: String,
      ),
    ],
    strategy: InheritanceType.tablePerClass,
    discriminatorColumn: 'dtype',
    discriminatorValue: 'UnionVehicle',
  );

  final car = _metadata<UnionCarEntity>(
    entityType: UnionCarEntity,
    simpleName: 'UnionCar',
    tableName: 'cars',
    columns: const [
      ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
      ColumnMetadata(
        name: 'vehicle_label',
        property: 'label',
        fieldType: String,
      ),
      ColumnMetadata(name: 'car_model', property: 'model', fieldType: String),
    ],
    strategy: InheritanceType.tablePerClass,
    discriminatorColumn: 'dtype',
    discriminatorValue: 'UnionCar',
    rootEntityType: UnionVehicleEntity,
  );

  return [root, car];
}
