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

/// {@template jetleaf_data_annotation_library}
/// 🏷 **Jetleaf Data Annotations Library**
///
/// Declarative annotations that describe how an entity is mapped, audited,
/// indexed, related, queried and transacted. They carry no behavior of their
/// own: the mapping, repository and transaction layers read them as metadata.
///
/// ### Exported groups
/// - **Entity and schema**: `@Entity`, `@Table`, `@Column`, `@Transient`,
///   `@Embeddable`, `@Embedded`, `@AttributeOverride`, `@MappedSuperclass`,
///   `@Inheritance`, `@DiscriminatorColumn`, `@DiscriminatorValue`.
/// - **Identifiers and generated values**: `@Id`, `@EmbeddedId`,
///   `@GeneratedValue`, `GenerationStrategy`, `@ValueGenerationType`.
/// - **Indexes and collections**: `@Index`, `@Indexes`, `@CollectionTable`,
///   `@ElementCollection`, `@MappedCollection`.
/// - **Auditing and versioning**: `@CreatedDate`, `@LastModifiedDate`,
///   `@CreatedBy`, `@LastModifiedBy`, `@DataVersion`.
/// - **Relationships and lazy loading**: `@OneToOne`, `@OneToMany`,
///   `@ManyToOne`, `@ManyToMany`, `CascadeType`, `FetchType`, `@Lazy`.
/// - **Lifecycle and domain events**: `@PrePersist`, `@PostPersist`,
///   `@PreUpdate`, `@PostUpdate`, `@PreRemove`, `@PostRemove`, `@PostLoad`,
///   `@EntityListeners`, `@DomainEvents`, `@AfterDomainEventPublication`.
/// - **Queries**: `@Query`, `@Modifying`, `@Param`, `@NamedQuery`,
///   `@NamedQueries`, `@Lock`, `@QueryHint`, `@QueryHints`, `@EntityGraph`,
///   `@Procedure`.
/// - **Transactions**: `@Transactional`, `Propagation`, `Isolation`.
/// - **Conversion and spatial**: `@Convert`, `@Enumerated`, `@Temporal`,
///   `@Lob`, `@Spatial`, `@SoftDelete`.
/// - **Document store**: `@Document`, `@DBField`, `@Indexed`,
///   `@CompoundIndex`, `@TextIndexed`, `@GeoSpatialIndexed`. MongoDB-only
///   annotations such as `@DBRef` and `@Tailable` live in
///   `package:jetleaf_data_mongo`.
/// - **Repository markers and migrations**: `@Repository` (re-exported from
///   `jetleaf_core`), `@NoRepositoryPod`, `@RepositoryDefinition`,
///   `@SchemaMigration`.
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/annotation.dart';
///
/// @Entity()
/// @Table(name: 'users')
/// class User {
///   @Id()
///   @GeneratedValue(strategy: GenerationStrategy.uuid)
///   String? id;
///
///   @Column(nullable: false, unique: true)
///   String? email;
///
///   @CreatedDate()
///   DateTime? createdAt;
/// }
/// ```
/// {@endtemplate}
library;

export 'package:jetleaf_core/core.dart' show Repository;

export './src/annotation/auditing.dart';
export './src/annotation/domain_events.dart';
export './src/annotation/collection.dart';
export './src/annotation/conversion.dart';
export './src/annotation/embedded.dart';
export './src/annotation/entity.dart';
export './src/annotation/inheritance.dart';
export './src/annotation/lazy.dart';
export './src/annotation/lifecycle.dart';
export './src/annotation/named_query.dart';
export './src/annotation/soft_delete.dart';
export './src/annotation/spatial.dart';
export './src/annotation/id.dart';
export './src/annotation/index.dart';
export './src/annotation/document.dart';
export './src/annotation/query.dart';
export './src/annotation/query_advanced.dart';
export './src/annotation/repository_markers.dart';
export './src/annotation/relationships.dart';
export './src/annotation/schema_migration.dart';
export './src/annotation/transactional.dart';
export './src/annotation/value_generation.dart';