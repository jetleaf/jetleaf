// test/query/manual_metadata.dart
//
// Hand-built EntityMetadata for the query unit tests. Nothing here touches the
// runtime registry or generated `_jetleaf` code: the metadata is constructed
// directly from ColumnMetadata / RelationshipMetadata descriptors.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/mapping/column_metadata.dart';
import 'package:jetleaf_data/src/mapping/entity_metadata.dart';
import 'package:jetleaf_data/src/mapping/relationship_metadata.dart';

/// Entity type used as the root of the manual metadata.
final class ManualUser {
  int id = 0;
  String email = '';
  String firstName = '';
  String lastName = '';
  int age = 0;
  bool active = false;
  DateTime createdAt = DateTime.fromMillisecondsSinceEpoch(0);
}

/// Target type of the `orders` collection relationship.
final class ManualOrder {}

/// Target type of the `profile` to-one relationship.
final class ManualProfile {
  String bio = '';
}

/// Builds metadata for [ManualUser] with scalar columns plus a to-many and a
/// to-one relationship, without any registry.
EntityMetadata<ManualUser> manualUserMetadata() => EntityMetadata<ManualUser>(
  entityClass: Class<ManualUser>(null, PackageNames.DATA),
  entityType: ManualUser,
  simpleName: 'ManualUser',
  tableName: 'manual_users',
  columns: const [
    ColumnMetadata(name: 'id', property: 'id', fieldType: int, isId: true),
    ColumnMetadata(name: 'email', property: 'email', fieldType: String),
    ColumnMetadata(name: 'first_name', property: 'firstName', fieldType: String),
    ColumnMetadata(name: 'last_name', property: 'lastName', fieldType: String),
    ColumnMetadata(name: 'age', property: 'age', fieldType: int),
    ColumnMetadata(name: 'active', property: 'active', fieldType: bool),
    ColumnMetadata(name: 'created_at', property: 'createdAt', fieldType: DateTime),
  ],
  relationships: const [
    RelationshipMetadata(
      property: 'orders',
      fieldType: List,
      type: RelationshipType.oneToMany,
      targetEntity: ManualOrder,
      mappedBy: 'user',
    ),
    RelationshipMetadata(
      property: 'profile',
      fieldType: ManualProfile,
      type: RelationshipType.oneToOne,
      targetEntity: ManualProfile,
      joinColumn: 'profile_id',
    ),
  ],
  indexes: const [],
  fields: const {},
);
