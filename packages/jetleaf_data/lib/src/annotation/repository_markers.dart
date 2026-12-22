// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta_meta.dart';

/// {@template jetleaf_no_repository_pod_annotation}
/// Marks a repository base interface as a **support type** that must not be
/// instantiated as a repository bean.
///
/// Repository scanning creates a proxy for every interface that extends a
/// repository contract. Base interfaces such as a shared `BaseRepository`
/// often exist only to declare common methods, so annotating them with
/// [NoRepositoryPod] tells the scanner to skip them and only create pods
/// for their concrete sub-interfaces.
///
/// ### Usage Example
/// ```dart
/// @NoRepositoryPod()
/// abstract class BaseRepository<T, ID> extends JetleafRepository<T, ID> {
///   Future<T?> findActiveById(ID id);
/// }
///
/// @Repository()
/// abstract class UserRepository extends BaseRepository<User, String> {}
/// ```
///
/// ### See Also
/// - [RepositoryDefinition]
/// {@endtemplate}
@Target({TargetKind.classType})
final class NoRepositoryPod extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_NoRepositoryPod_class}
  /// Reflective [Class] handle for [NoRepositoryPod].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<NoRepositoryPod> CLASS = Class<NoRepositoryPod>(null, PackageNames.DATA);

  /// {@macro jetleaf_no_repository_pod_annotation}
  const NoRepositoryPod();

  @override
  Type get annotationType => NoRepositoryPod;

  @override
  List<Object?> equalizedProperties() => [NoRepositoryPod];
}

/// {@template jetleaf_repository_definition_annotation}
/// Declares a repository's **domain type** and **identifier type** directly on
/// the interface, without extending a typed repository base.
///
/// The repository scanner reads the two types to resolve the entity metadata
/// and the id conversion used by query methods. Use it for minimal
/// repositories that should not inherit the full CRUD contract:
///
/// ### Usage Example
/// ```dart
/// @RepositoryDefinition(User, String)
/// abstract class UserReader {
///   Future<User?> findByEmail(String email);
/// }
/// ```
///
/// ### See Also
/// - [NoRepositoryPod]
/// - [Repository]
/// {@endtemplate}
@Target({TargetKind.classType})
final class RepositoryDefinition extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_RepositoryDefinition_class}
  /// Reflective [Class] handle for [RepositoryDefinition].
  ///
  /// It identifies the annotation in the runtime registry under
  /// [PackageNames.DATA] for mirror-free `Class<T>()` lookups.
  /// {@endtemplate}
  static final Class<RepositoryDefinition> CLASS = Class<RepositoryDefinition>(null, PackageNames.DATA);

  /// {@template jetleaf_repository_definition_domain_type}
  /// The domain (entity) type managed by the repository.
  ///
  /// The scanner uses it to resolve the entity metadata that query methods are
  /// compiled against.
  /// {@endtemplate}
  final Type domainType;

  /// {@template jetleaf_repository_definition_id_type}
  /// The identifier type of the domain type.
  ///
  /// It drives the id conversion applied to query parameters and results.
  /// {@endtemplate}
  final Type idType;

  /// {@macro jetleaf_repository_definition_annotation}
  ///
  /// ### Parameters
  /// - [domainType]: the entity type.
  /// - [idType]: the entity's identifier type.
  const RepositoryDefinition(this.domainType, this.idType);

  @override
  Type get annotationType => RepositoryDefinition;

  @override
  List<Object?> equalizedProperties() => [domainType, idType];
}