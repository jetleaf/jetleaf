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

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/annotation.dart';
import 'package:jetleaf_data/mapping.dart';
import 'package:test/test.dart';

/// Entity registered by hand, without any `_jetleaf` AOT output.
class RuntimeRegisteredUser {
  int? id;
  String? name;

  RuntimeRegisteredUser();
}

const String _qualifiedName = 'runtime_registration.RuntimeRegisteredUser';

/// Builds an [AnnotationDeclaration] from a live annotation [instance].
///
/// The AOT registry normally does this for every annotation it emits. The
/// runtime-only test needs the same shape so [Class.getDirectAnnotation] can
/// materialize `@Entity` and `@Id` from a hand-built declaration.
AnnotationDeclaration _annotation<T>(T instance, String name) {
  final link = StandardLinkDeclaration(
    name: name,
    type: T,
    pointerType: T,
    qualifiedName: 'runtime_registration.$name',
    isPublic: true,
    isSynthetic: true,
  );

  return StandardAnnotationDeclaration(
    linkDeclaration: link,
    instance: instance,
    isPublic: true,
    isSynthetic: true,
    name: name,
    type: T,
    fields: const {},
    userProvidedValues: const {},
  );
}

/// Link declaration for a field type, as the AOT registry emits it.
LinkDeclaration _typeLink(Type type) => StandardLinkDeclaration(
  name: type.toString(),
  type: type,
  pointerType: type,
  qualifiedName: type.toString().contains('.')
      ? type.toString()
      : 'dart:core.${type.toString()}',
  isPublic: true,
  isSynthetic: true,
);

void main() {
  test('EntityMetadataBuilder works from a runtime-registered declaration', () {
    final library = StandardLibraryDeclaration(
      uri: 'package:runtime_registration/runtime_registration.dart',
      name: 'runtime_registration',
      isPublic: true,
      isSynthetic: true,
      parentPackage: const MaterialPackage(
        name: 'runtime_registration',
        version: '1.0.0',
        isRootPackage: false,
        filePath: null,
        rootUri: null,
        dependencies: [],
        devDependencies: [],
        jetleafDependencies: [],
      ),
    );

    final classLink = StandardLinkDeclaration(
      name: 'RuntimeRegisteredUser',
      type: RuntimeRegisteredUser,
      pointerType: RuntimeRegisteredUser,
      qualifiedName: _qualifiedName,
      isPublic: true,
      isSynthetic: true,
    );

    final idField = StandardFieldDeclaration(
      name: 'id',
      type: int,
      parentClass: classLink,
      linkDeclaration: _typeLink(int),
      annotations: [_annotation(const Id(), 'Id')],
      isPublic: true,
      isSynthetic: false,
    );

    final nameField = StandardFieldDeclaration(
      name: 'name',
      type: String,
      parentClass: classLink,
      linkDeclaration: _typeLink(String),
      isPublic: true,
      isSynthetic: false,
    );

    final declaration = StandardClassDeclaration(
      name: 'RuntimeRegisteredUser',
      type: RuntimeRegisteredUser,
      library: library,
      qualifiedName: _qualifiedName,
      annotations: [_annotation(const Entity(), 'Entity')],
      fields: [idField, nameField],
      isPublic: true,
      isSynthetic: false,
    );

    // No AOT registry: register the declaration and its reified type by hand.
    EntityMetadataBuilder.registerEntity<RuntimeRegisteredUser>(
      declaration: declaration,
      superClass: Object,
    );

    final metadata = const EntityMetadataBuilder()
        .build<RuntimeRegisteredUser>(Class<RuntimeRegisteredUser>());

    expect(metadata.getTableName(), 'runtime_registered_user');
    expect(metadata.getColumns().map((column) => column.getProperty()), containsAll(['id', 'name']));
    expect(metadata.getIdColumn()?.getProperty(), 'id');
  });
}
