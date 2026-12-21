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

import 'package:jetleaf_plugin/jetleaf_plugin.dart';

import './lazy_relationship.dart';

/// {@template jetleaf_data_lazy_relationship_emitter}
/// Emits the generated extension that gives an entity an explicit,
/// asynchronous access path for its `@Lazy()` relationships.
///
/// The output is deterministic: imports are sorted, entity order is fixed by
/// the writer, and relationships keep source declaration order.
///
/// ### Generated shape
/// ```dart
/// extension $UserLazy on User {
///   static final Expando<LazyReference<Profile>> _profileReference = ...;
///
///   LazyReference<Profile> get profileReference { ... }
///
///   Future<Profile?> loadProfile(
///     LazyLoader loader, {
///     PersistenceContext? context,
///     CrudRepository<dynamic, dynamic>? repository,
///   }) => ...;
/// }
/// ```
///
/// The generated documentation states explicitly that this is async loading,
/// not a transparent proxy: reading the entity field stays synchronous and
/// never triggers I/O.
/// {@endtemplate}
final class LazyRelationshipEmitter extends AotSubRegistrarWriter {
  /// {@macro jetleaf_data_lazy_relationship_emitter}
  const LazyRelationshipEmitter();

  /// Emits the source for [model].
  String emit(LazyEntityModel model) {
    final buffer = StringBuffer();
    writeGeneratedHeader(
      buffer,
      'Explicit lazy relationship accessors for ${model.className}.',
    );

    final entityImports = <String>{
      model.ownerImport,
      for (final relationship in model.relationships) relationship.targetImport,
    }.toList()..sort();

    buffer.writeln(
      "import 'package:jetleaf_data/persistence.dart' "
      'show DefaultLazyLoader, LazyLoader, LazyReference, PersistenceContext;',
    );
    buffer.writeln(
      "import 'package:jetleaf_data/repository.dart' show CrudRepository;",
    );
    buffer.writeln();
    for (final import in entityImports) {
      buffer.writeln("import '$import';");
    }
    buffer.writeln();

    buffer.writeln(
      '/// Explicit asynchronous loading for lazy relationships on '
      '[${model.className}].',
    );
    buffer.writeln('///');
    buffer.writeln(
      '/// This is **not** a transparent lazy proxy. Dart '
      'property access',
    );
    buffer.writeln(
      '/// is synchronous and database I/O is asynchronous, so '
      'reading a relationship',
    );
    buffer.writeln(
      '/// field never triggers a query. Each accessor below is an '
      'explicit `Future`',
    );
    buffer.writeln(
      '/// and each cached reference loads at most once until '
      '`clear()` is called.',
    );
    buffer.writeln('///');
    buffer.writeln('/// Generated from `${model.sourcePath}`.');
    buffer.writeln('extension ${model.extensionName} on ${model.className} {');

    for (var index = 0; index < model.relationships.length; index++) {
      if (index > 0) buffer.writeln();
      _writeRelationship(buffer, model, model.relationships[index]);
    }

    buffer.writeln('}');
    return buffer.toString();
  }

  void _writeRelationship(
    StringBuffer buffer,
    LazyEntityModel model,
    LazyRelationship relationship,
  ) {
    final property = relationship.property;
    final target = relationship.targetType;
    final cacheType = relationship.isToMany()
        ? 'LazyReference<List<$target>>'
        : 'LazyReference<$target>';
    final referenceType = relationship.isToMany()
        ? 'LazyReference<List<$target>>'
        : 'LazyReference<$target>';

    buffer.writeln('  /// Per-owner cache of the [$property] reference.');
    buffer.writeln('  ///');
    buffer.writeln(
      '  /// Keyed by entity identity through [Expando], so two instances '
      'of',
    );
    buffer.writeln('  /// [${model.className}] never share a loaded value.');
    buffer.writeln(
      '  static final Expando<$cacheType> '
      '${relationship.cacheFieldName} =',
    );
    buffer.writeln(
      "      Expando<$cacheType>('${model.className}.$property');",
    );
    buffer.writeln();

    buffer.writeln(
      '  /// Cached, explicitly asynchronous reference for '
      '[$property].',
    );
    buffer.writeln('  ///');
    buffer.writeln(
      '  /// The first `get()` runs one load; later calls return the '
      'cached',
    );
    buffer.writeln(
      '  /// value (including an absent `null`). Call `clear()` to '
      'reload.',
    );
    buffer.writeln(
      '  $referenceType get ${relationship.referenceGetterName} {',
    );
    buffer.writeln('    final cached = ${relationship.cacheFieldName}[this];');
    buffer.writeln('    if (cached != null) return cached;');
    buffer.writeln();
    buffer.writeln('    late final $referenceType reference;');
    buffer.writeln('    reference = $referenceType(');
    buffer.writeln('      owner: this,');
    buffer.writeln("      property: '$property',");
    buffer.writeln(
      '      loader: () => const DefaultLazyLoader()'
      '.${relationship.isToMany() ? 'loadMany' : 'loadOne'}<$target>(',
    );
    buffer.writeln('        owner: this,');
    buffer.writeln("        property: '$property',");
    buffer.writeln('        reference: reference,');
    if (relationship.isToMany()) {
      buffer.writeln('        ownerId: ${relationship.ownerIdExpression},');
      buffer.writeln("        mappedBy: '${relationship.mappedBy}',");
    } else {
      buffer.writeln(
        '        foreignKey: ${relationship.foreignKeyExpression},',
      );
    }
    buffer.writeln('      ),');
    buffer.writeln('    );');
    buffer.writeln('    ${relationship.cacheFieldName}[this] = reference;');
    buffer.writeln('    return reference;');
    buffer.writeln('  }');
    buffer.writeln();

    buffer.writeln('  /// Explicitly loads [$property] through [loader].');
    buffer.writeln('  ///');
    buffer.writeln(
      '  /// This awaits real I/O; it is not a transparent getter.',
    );
    if (relationship.isToMany()) {
      buffer.writeln('  Future<List<$target>> ${relationship.loadMethodName}(');
    } else {
      buffer.writeln(
        '  Future<$target${relationship.targetNullable ? '?' : ''}> '
        '${relationship.loadMethodName}(',
      );
    }
    buffer.writeln('    LazyLoader loader, {');
    buffer.writeln('    PersistenceContext? context,');
    buffer.writeln('    CrudRepository<dynamic, dynamic>? repository,');
    buffer.writeln('  }) =>');
    buffer.writeln(
      '      loader.${relationship.isToMany() ? 'loadMany' : 'loadOne'}'
      '<$target>(',
    );
    buffer.writeln('        owner: this,');
    buffer.writeln("        property: '$property',");
    buffer.writeln('        reference: ${relationship.referenceGetterName},');
    if (relationship.isToMany()) {
      buffer.writeln('        ownerId: ${relationship.ownerIdExpression},');
      buffer.writeln("        mappedBy: '${relationship.mappedBy}',");
    } else {
      buffer.writeln(
        '        foreignKey: ${relationship.foreignKeyExpression},',
      );
    }
    buffer.writeln('        context: context,');
    buffer.writeln('        repository: repository,');
    buffer.writeln('      );');
  }
}
