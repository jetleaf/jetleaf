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

import 'dart:convert';

import 'package:jetleaf_core/lang.dart';

import '../../exception/migration_exception.dart';

/// {@template jetleaf_data_migration_resource_migration_resource_loader}
/// A pluggable source of migration resources: SQL scripts, callbacks and
/// snapshots that the migration engine reads, applies and records.
///
/// A loader is addressed by a *location* string (an absolute or relative
/// directory, or a package-relative asset path such as `resources/db/migration`)
/// and exposes a small file-like surface over it: [list] the names under a
/// location, [read] or [readBytes] one of them, and [write] when the backing
/// store is writable. [supports] and [exists] let callers pick a loader before
/// touching it.
///
/// The abstraction exists so the engine does not care where migrations live.
/// The filesystem loader serves local directories, the asset loader serves
/// bundled package resources, and the composite loader fans out across
/// several of them.
///
/// ### Contract and invariants
/// - Resource names are relative to their location and use `/` as the
///   separator on every platform, so a name from [list] can be passed straight
///   back to [read], [readBytes] or [write].
/// - [exists] defaults to [supports]; a loader whose storage can disappear
///   should override it.
/// - [write] is optional: the default implementation throws, which keeps
///   read-only loaders safe.
/// - [readBytes] defaults to UTF-8 encoding [read]; binary stores must
///   override it.
///
/// ### Example
/// ```dart
/// Future<void> printMigrations(MigrationResourceLoader loader) async {
///   const location = 'db/migration';
///   if (!await loader.exists(location)) return;
///
///   for (final name in await loader.list(location)) {
///     final sql = await loader.read(location, name);
///     print('$name: ${sql.length} characters');
///   }
/// }
/// ```
///
/// ### See Also
/// - [AbstractMigrationResourceLoader]
/// - [MigrationException]
/// {@endtemplate}
abstract interface class MigrationResourceLoader {
  /// {@template jetleaf_data_migration_resource_migration_resource_loader_class}
  /// Reflective [Class] handle for [MigrationResourceLoader], scoped to the
  /// [PackageNames.DATA] package.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. Framework code and
  /// generated registries use this handle to identify the type at runtime
  /// without relying on `dart:mirrors`.
  /// {@endtemplate}
  static final Class<MigrationResourceLoader> CLASS = Class<MigrationResourceLoader>(null, PackageNames.DATA);

  /// {@template jetleaf_data_migration_resource_migration_resource_loader_supports}
  /// Reports whether this loader can handle [location].
  ///
  /// A location is the string that names where migration resources live: an
  /// absolute or relative directory, or a scheme-prefixed reference such as
  /// `resources/db/migration`. Callers probe each candidate loader with this
  /// method before asking it to [list], [read], [readBytes] or [write], and
  /// composite loaders use it to route a request to the right delegate.
  ///
  /// ### Parameters
  /// - [location]: the resource location to test.
  ///
  /// ### Returns
  /// `true` when this loader understands [location], otherwise `false`.
  ///
  /// ### Contract and invariants
  /// - The check is about the shape of the location, not whether anything is
  ///   stored there; use [exists] for that.
  /// - Implementations should be cheap and free of side effects.
  ///
  /// ### See Also
  /// - [exists]
  /// {@endtemplate}
  bool supports(String location);

  /// {@template jetleaf_data_migration_resource_migration_resource_loader_exists}
  /// Checks whether [location] is supported and actually present.
  ///
  /// The default implementation only asks [supports], so it assumes any
  /// supported location is reachable. Loaders backed by storage that can
  /// disappear, such as a directory or a bundled asset, override it to inspect
  /// the real resource. Callers use it before listing so a missing location is
  /// skipped instead of failing.
  ///
  /// ### Parameters
  /// - [location]: the resource location to check.
  ///
  /// ### Returns
  /// A future that completes with `true` when [location] is supported and
  /// reachable, otherwise `false`.
  ///
  /// ### Notes
  /// Because the default delegates to [supports], it can report `true` for a
  /// location that does not exist; override it when that distinction matters.
  ///
  /// ### See Also
  /// - [supports]
  /// {@endtemplate}
  Future<bool> exists(String location) async => supports(location);

  /// {@template jetleaf_data_migration_resource_migration_resource_loader_list}
  /// Enumerates the resource names stored under [location].
  ///
  /// Names are relative to [location] and use `/` as the separator on every
  /// platform, so each one can be passed straight back to [read], [readBytes]
  /// or [write]. Nested files keep their sub-path (`v1/init.sql`). A location
  /// that holds no resources yields an empty list rather than failing, which
  /// lets callers treat "nothing to migrate" and "empty directory" alike.
  ///
  /// ### Parameters
  /// - [location]: the directory or bundle to enumerate.
  ///
  /// ### Returns
  /// A future with the resource names, typically in sorted order.
  ///
  /// ### See Also
  /// - [read]
  /// {@endtemplate}
  Future<List<String>> list(String location);

  /// {@template jetleaf_data_migration_resource_migration_resource_loader_read_bytes}
  /// Reads [name] under [location] as raw bytes.
  ///
  /// The default implementation UTF-8 encodes [read], so loaders that already
  /// produce text get byte access for free. Override it when the stored
  /// resource is binary, such as an image or a compressed snapshot, and the
  /// bytes must be returned unchanged.
  ///
  /// ### Parameters
  /// - [location]: the resource location.
  /// - [name]: the resource name, as returned by [list].
  ///
  /// ### Returns
  /// A future with the resource content as bytes.
  ///
  /// ### See Also
  /// - [read]
  /// {@endtemplate}
  Future<List<int>> readBytes(String location, String name) async =>
      utf8.encode(await read(location, name));

  /// {@template jetleaf_data_migration_resource_migration_resource_loader_read}
  /// Reads [name] under [location] as text.
  ///
  /// This is the primitive the other read operations build on: [readBytes]
  /// encodes its result, and [write] is its counterpart. The resource must
  /// exist; implementations fail when it cannot be found.
  ///
  /// ### Parameters
  /// - [location]: the resource location.
  /// - [name]: the resource name, as returned by [list].
  ///
  /// ### Returns
  /// A future with the decoded text of the resource.
  ///
  /// ### Throws
  /// When [name] does not exist under [location], the error chosen by the
  /// implementation, for example a [MigrationException].
  ///
  /// ### See Also
  /// - [readBytes]
  /// - [write]
  /// {@endtemplate}
  Future<String> read(String location, String name);

  /// {@template jetleaf_data_migration_resource_migration_resource_loader_write}
  /// Writes [content] as [name] under [location], when the location is
  /// writable.
  ///
  /// The default implementation refuses every write by throwing, so read-only
  /// loaders, such as asset bundles, inherit a safe behaviour. Loaders backed
  /// by a writable store override it to create [name] and persist [content],
  /// typically creating parent directories first.
  ///
  /// ### Parameters
  /// - [location]: the resource location.
  /// - [name]: the resource name to create or replace.
  /// - [content]: the text to store.
  ///
  /// ### Throws
  /// [MigrationException] by default, because the location is treated as
  /// read-only.
  ///
  /// ### See Also
  /// - [read]
  /// {@endtemplate}
  Future<void> write(String location, String name, String content) async {
    throw MigrationException('Location "$location" is read-only for $runtimeType');
  }
}

/// {@template jetleaf_data_migration_resource_migration_resource_loader_abstract_migration_resource_loader}
/// A [MigrationResourceLoader] base that keeps the optional members at their
/// defaults, so a concrete loader only implements [MigrationResourceLoader.supports],
/// [MigrationResourceLoader.list] and [MigrationResourceLoader.read].
///
/// It removes boilerplate: subclasses inherit the default
/// [MigrationResourceLoader.exists] (delegating to [supports]), the UTF-8
/// [MigrationResourceLoader.readBytes] (encoding [read]) and the read-only
/// [MigrationResourceLoader.write] that throws a [MigrationException].
/// Override any of them when the backing store differs, for example a binary
/// asset or a writable directory.
///
/// ### See Also
/// - [MigrationResourceLoader]
/// - [MigrationException]
/// {@endtemplate}
abstract class AbstractMigrationResourceLoader implements MigrationResourceLoader {
  /// {@template jetleaf_data_migration_resource_migration_resource_loader_abstract_migration_resource_loader_class}
  /// Reflective [Class] handle for [AbstractMigrationResourceLoader],
  /// scoped to the [PackageNames.DATA] package.
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. Framework code and
  /// generated registries use this handle to identify the type at runtime
  /// without relying on `dart:mirrors`.
  /// {@endtemplate}
  static final Class<AbstractMigrationResourceLoader> CLASS = Class<AbstractMigrationResourceLoader>(null, PackageNames.DATA);
  /// {@template jetleaf_data_migration_resource_migration_resource_loader_abstract_migration_resource_loader_constructor}
  /// Creates a stateless loader base.
  ///
  /// The constructor takes no arguments; any configuration belongs to the
  /// subclass. Instances are cheap to build, which matters because loaders are
  /// often created per migration run or registered as shared pods.
  /// {@endtemplate}
  const AbstractMigrationResourceLoader();

  @override
  Future<bool> exists(String location) async => supports(location);

  @override
  Future<List<int>> readBytes(String location, String name) async =>
      utf8.encode(await read(location, name));

  @override
  Future<void> write(String location, String name, String content) async {
    throw MigrationException('Location "$location" is read-only for $runtimeType');
  }
}