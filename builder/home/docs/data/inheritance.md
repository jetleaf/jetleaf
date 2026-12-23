---
title: Inheritance
description: "Map class hierarchies with @MappedSuperclass and @Inheritance across single-table, joined and table-per-class storage."
---

# Inheritance

Jetleaf maps entity hierarchies in three ways and lets you choose per root.
`@MappedSuperclass` shares fields without a table, and `@Inheritance` decides
how subclasses are stored.

## Annotations

| Annotation | Target | Options | Effect |
| --- | --- | --- | --- |
| `@MappedSuperclass()` | class | none | Copies fields into every subclass; no table, no id required |
| `@Inheritance({strategy})` | class | `strategy`, default `InheritanceType.singleTable` | Selects the storage model for the hierarchy |
| `@DiscriminatorColumn({name})` | class | `name`, default `dtype` | Names the discriminator column |
| `@DiscriminatorValue(value)` | class | positional `value` | Sets a class's discriminator value; default is the simple class name |

`InheritanceType` has three values:

| Value | Storage | Trade-off |
| --- | --- | --- |
| `singleTable` | One table for the whole hierarchy | Fast reads, many nullable columns |
| `joined` | One table per class, joined on the identifier | Normalized, more joins |
| `tablePerClass` | Each concrete class repeats inherited columns | No joins, duplicated columns |

## Sharing fields with `@MappedSuperclass`

```dart title="lib/base_entity.dart"
@MappedSuperclass()
class BaseEntity {
  @CreatedDate()
  DateTime? createdAt;

  @LastModifiedDate()
  DateTime? updatedAt;

  @DataVersion()
  int? version;
}

@Entity()
@Table(name: 'articles')
class Article extends BaseEntity {
  @Id()
  @GeneratedValue()
  int? id;

  String title = '';

  Article();
}
```

`EntityMetadata.getMappedSuperclasses()` lists the superclass names that
contributed fields. A mapped superclass needs no `@Id` and gets no table.

## Metadata

For an entity in a hierarchy, `EntityMetadata` exposes:

| Member | Meaning |
| --- | --- |
| `getInheritanceStrategy()` | The root's `InheritanceType`, or `null` |
| `getDiscriminatorColumn()` | Column name, default `dtype` |
| `getDiscriminatorValue()` | This class's value |
| `getRootEntityType()` | The root type for a subclass, or `null` |
| `getMappedSuperclasses()` | Contributing mapped superclasses |

The strategy is read from the hierarchy root: the walk starts at the class and
continues to `Object`, and the last `@Inheritance`-annotated `@Entity` found (the
least derived) wins. A strategy declared on a subclass is therefore ignored.

## Single table

The root table holds every row of the hierarchy. Subclass-specific fields become nullable columns in the same table.

Reads:

- A root query is **not** filtered by discriminator. It projects the
  discriminator and the row mapper hydrates the concrete subtype, so a base
  repository sees subclass rows.
- A subclass query adds a discriminator filter.
- Subtype-only predicates resolve against the shared table.

```dart title="lib/animal.dart"
@Entity()
@Table(name: 'animals')
@Inheritance(strategy: InheritanceType.singleTable)
class Animal {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? species;

  Animal();
}

@Entity()
@Table(name: 'dogs')
class Dog extends Animal {
  String? breed;

  Dog();
}
```

A `Dog` saved through `DogRepository` comes back as a `Dog` from
`AnimalRepository.findAll()`, and `DogRepository.findByBreed` works against the
shared table.

Writes insert or update one row in the root table and set the discriminator.

## Joined

Each class has its own table, keyed by the shared identifier.

```dart title="lib/payment.dart"
@Entity()
@Table(name: 'payments')
@Inheritance(strategy: InheritanceType.joined)
@DiscriminatorColumn(name: 'payment_type')
class Payment {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  int amount = 0;

  Payment();
}

@Entity()
@Table(name: 'card_payments')
@DiscriminatorValue('card')
class CardPayment extends Payment {
  String? cardNumber;

  CardPayment();
}
```

Reads are planned by `InheritancePlan` in `jetleaf_data_sql`:

| Member | Meaning |
| --- | --- |
| `build(dialect, metadata, hierarchy)` | Returns a plan or `null` |
| `getFrom()` | The root table with its alias |
| `getJoins()` | Left joins from the root to the queried type |
| `getProjection()` | Column list, each qualified by the table that declares it |
| `suppressesDiscriminator()` | Whether the query already targets one subtype |
| `aliasForColumn(columnName)` | The alias that owns a column |

A subclass query joins the subclass table to its ancestors by identifier and
qualifies predicates, sorting and paging on the outer query. A root query
left-joins every concrete subclass and projects a discriminator `CASE` so
polymorphic rows hydrate the actual subtype.

Writes insert the root row, then each subclass row with the same identifier.
Updates touch each owning table. Deletes run leaf first, then ancestors.

## Table per class

Each concrete class repeats the inherited columns in its own table. The query
source is `UNION ALL` over the member tables.

- Projection, predicates, sort, paging, `count`, `exists` and `findById` on the
  root all operate on the union. Each member's select projects a discriminator
  literal, so polymorphic rows hydrate the actual subtype.
- A subclass query targets its own table directly; it does not build the union.
- A subclass delete touches only its own table, while a root delete fans out to
  every member table.

```dart title="lib/vehicle.dart"
@Entity()
@Table(name: 'vehicles')
@Inheritance(strategy: InheritanceType.tablePerClass)
class Vehicle {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'vehicle_label')
  String? label;

  Vehicle();
}

@Entity()
@Table(name: 'cars')
class Car extends Vehicle {
  @Column(name: 'car_model')
  String? model;

  Car();
}
```

## Writes

`HierarchyWritePlan` (in `jetleaf_data`) describes a write across a hierarchy:

| Member | Meaning |
| --- | --- |
| `getStrategy()` | The hierarchy strategy |
| `getTables()` | Every participating table |
| `getInsertTables()` | Tables that receive an insert, root first |
| `getUpdateTables()` | Tables that receive an update |
| `getDeleteTables()` | Tables that receive a delete, deepest first |
| `getIdColumn()` | The shared identifier |
| `getDiscriminatorColumn()` / `getDiscriminatorValue()` | Discriminator details |
| `getDiscriminatorTables()` | Tables that own the discriminator |
| `getSoftDeleteTables()` | Tables that own the soft-delete flag |
| `isRoot()` / `isJoined()` / `isMultiTable()` | Shape checks |

`HierarchyWriteTable` describes one table: `getTableName()`,
`getInsertColumns()`, `getUpdateColumns()`, `getWhereColumns()`,
`getIdColumn()`, `ownsVersion()`, `ownsDiscriminator()`, `ownsSoftDelete()` and
`isRelationshipColumn(column)`.

`jetleaf_data_sql` renders explicit-column DML for this plan:
`buildInsertQueryFor`, `buildUpdateQueryFor` and `buildDeleteQueryFor`, with
optional table overrides. Update and delete address exactly one row by id (plus
the version column under optimistic locking).

### Bulk deletes

A single-table `DELETE` cannot span the tables of a joined hierarchy or a
table-per-class root, so it is rejected with `UnsupportedOperationException`.
Delete entity instances so every table is handled, use an explicit `@Query`, or
delete a table-per-class subclass (which stays allowed).

Reads do not have this restriction.

## Relationships and collections

Relationship columns are owned by the table that declares them
(`isRelationshipColumn`). Element-collection and join tables are created per
entity in the usual way and are not part of the hierarchy tables.

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

The `data_app` sample exercises all three models:

```dart title="lib/domain/repositories.dart"
@Repository()
abstract class AnimalRepository extends JetleafRepository<Animal, String> {}

@Repository()
abstract class DogRepository extends JetleafRepository<Dog, String> {
  Future<List<Dog>> findByBreed(String breed);
}

@Repository()
abstract class VehicleRepository extends JetleafRepository<Vehicle, String> {}

@Repository()
abstract class CarRepository extends JetleafRepository<Car, String> {
  Future<List<Car>> findByModel(String model);
}

@Repository()
abstract class PaymentRepository extends JetleafRepository<Payment, String> {}

@Repository()
abstract class CardPaymentRepository extends JetleafRepository<CardPayment, String> {
  Future<List<CardPayment>> findByCardNumber(String cardNumber);
}
```

```dart title="lib/domain/entities.dart"
// Animal / Dog use singleTable, Vehicle / Car tablePerClass,
// Payment / CardPayment joined. See the snippets above.
```

```dart title="lib/inheritance_runner.dart"
@Service()
class InheritanceRunner {
  InheritanceRunner(
    this._animals,
    this._dogs,
    this._vehicles,
    this._cars,
    this._payments,
    this._cardPayments,
  );

  final AnimalRepository _animals;
  final DogRepository _dogs;
  final VehicleRepository _vehicles;
  final CarRepository _cars;
  final PaymentRepository _payments;
  final CardPaymentRepository _cardPayments;

  Future<void> run() async {
    final dog = await _dogs.save(Dog()
      ..species = 'canine'
      ..breed = 'collie');
    final animals = await _animals.findAll();
    print('dogs seen from the root: ${animals.whereType<Dog>().length}');
    print('id preserved: ${animals.any((a) => a.id == dog.id)}');

    final car = await _cars.save(Car()
      ..label = 'sedan'
      ..model = 'model-s');
    final vehicles = await _vehicles.findAll();
    print('cars through the union: ${vehicles.whereType<Car>().length}');
    print('findById: ${(await _vehicles.findById(car.id!)).runtimeType}');

    final card = await _cardPayments.save(CardPayment()..cardNumber = '4111');
    print('joined read: ${(await _payments.findById(card.id!)).runtimeType}');
    await _cardPayments.delete(card);
  }
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/inheritance_runner.dart';

@JetleafApplicationStarter()
class InheritanceApplication implements CommandLineRunner {
  InheritanceApplication(this._runner);

  final InheritanceRunner _runner;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) => _runner.run();
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    InheritanceApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## Interactions

| Feature | Interaction |
| --- | --- |
| Soft delete | Each table that owns the flag participates (`getSoftDeleteTables`) |
| Optimistic locking | The table that owns the version column writes it (`ownsVersion`) |
| Embedded ids | A composite identifier lives on the root |
| Fetch joins | To-one eager paths join as usual, within a hierarchy query |
| Bulk operations | Restricted for joined and table-per-class roots |
| MongoDB | No joined hierarchy; a document hierarchy stores discriminator fields in one collection |

## Caveats

- `@Inheritance` is read from the hierarchy root; a strategy on a subclass is
  ignored.
- `singleTable` needs nullable columns for every subclass-specific field.
- `update` in `ddl-auto` may alter columns but never renames or drops them, so
  changing a strategy on an existing schema requires a migration.
- Inheritance metadata is cached; run a hot reload or restart after changing a
  hierarchy.
- Joined root reads left-join every concrete subclass, which grows with the
  hierarchy.
- The union source of table-per-class loses duplicate rows only if you add
  `DISTINCT`; a plain `UNION ALL` keeps them.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| Subclass rows load as the base type | Missing discriminator value | Add `@DiscriminatorValue` or rely on the class name |
| Bulk delete throws | Joined or table-per-class root | Delete instances or use `@Query` |
| Column is always null | Single-table column for another subtype | Expected; only that subtype writes it |
| Wrong table after a strategy change | Cached metadata and an unchanged schema | Rebuild and migrate |
| Foreign key failure on insert | A hierarchy table was bypassed | Let the write plan insert every table |
| Root query misses rows | A discriminator filter was added by hand | Let the planner project the discriminator |
