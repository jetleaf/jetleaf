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

/// {@template jetleaf_generation_event}
/// The persistence event that triggers a value generator.
///
/// Stored on [ValueGenerationType] and checked at save time: the repository
/// asks the event whether the generator applies to the current insert or
/// update.
/// {@endtemplate}
enum GenerationEvent {
  /// {@template jetleaf_generation_event_insert}
  /// Runs before an insert.
  ///
  /// A generator declared with this event does not run on updates.
  /// {@endtemplate}
  insert,

  /// {@template jetleaf_generation_event_update}
  /// Runs before an update.
  ///
  /// A generator declared with this event does not run on inserts.
  /// {@endtemplate}
  update,

  /// {@template jetleaf_generation_event_always}
  /// Runs before both.
  ///
  /// It matches inserts and updates alike.
  /// {@endtemplate}
  always;

  /// {@template jetleaf_generation_event_applies_to_insert}
  /// Returns `true` when the generator should run for an insert.
  ///
  /// ### Returns
  /// `true` for [insert] and [always], `false` for [update].
  /// {@endtemplate}
  bool appliesToInsert() => this == insert || this == always;

  /// {@template jetleaf_generation_event_applies_to_update}
  /// Returns `true` when the generator should run for an update.
  ///
  /// ### Returns
  /// `true` for [update] and [always], `false` for [insert].
  /// {@endtemplate}
  bool appliesToUpdate() => this == update || this == always;
}

/// {@template jetleaf_value_generation_type_annotation}
/// Meta-annotation used to declare a **custom generated value** for a field.
///
/// Unlike `@IdGeneratorType`, which targets the identifier, this applies to any
/// column and can run on insert, update, or both. Annotate your own field
/// annotation with [ValueGenerationType], then place it on the field:
///
/// ### Usage Example
/// ```dart
/// @ValueGenerationType(ClassType<TenantStampGenerator>(), event: GenerationEvent.always)
/// @Target({TargetKind.field})
/// final class TenantStamp extends ReflectableAnnotation with EqualsAndHashCode {
///   const TenantStamp();
///
///   @override
///   Type get annotationType => TenantStamp;
///
///   @override
///   List<Object?> equalizedProperties() => const [];
/// }
///
/// @Entity()
/// class Invoice {
///   @TenantStamp()
///   String? tenant;
/// }
/// ```
///
/// ### Generator contract
/// The class named by [generator] must implement `ValueGenerator` from
/// `package:jetleaf_data/jetleaf_data.dart` and have a public no-argument
/// constructor. It is created reflectively and cached per repository; a `null`
/// result leaves the field unchanged.
///
/// ### When it runs
/// Metadata building resolves the meta-annotation on each field and stores the
/// generator class and [event] on the column. On save, the repository runs each
/// configured generator whose [event] matches (insert or update), passes a
/// value-generation context, and writes a non-null result back into the entity
/// before the statement is built.
///
/// ### Contract and invariants
/// - The annotation targets annotation classes, not fields directly.
/// - A generator that does not implement `ValueGenerator` fails at first use
///   with `EntityMappingException`.
/// - One generator instance serves all entities of a repository.
///
/// ### See Also
/// - `IdGeneratorType`
/// - `ValueGenerator`
/// - [GenerationEvent]
/// {@endtemplate}
@Target({TargetKind.classType})
final class ValueGenerationType extends ReflectableAnnotation with EqualsAndHashCode {
  /// {@template jetleaf_value_generation_type_class_handle}
  /// Reflective [Class] handle for [ValueGenerationType].
  ///
  /// A [Class] is Jetleaf's mirror-free type descriptor. The handle identifies
  /// the type in the materialized runtime registry so `Class<T>()`
  /// comparisons and lookups work without mirrors.
  /// {@endtemplate}
  static final Class<ValueGenerationType> CLASS =
      Class<ValueGenerationType>(null, PackageNames.DATA);

  /// {@template jetleaf_value_generation_type_generator_field}
  /// The generator class.
  ///
  /// Typed as `ClassType<Object>` so the annotation contract does not depend on
  /// the mapping layer; the class is resolved and validated when the generator
  /// is first instantiated.
  /// {@endtemplate}
  final ClassType<Object> generator;

  /// {@template jetleaf_value_generation_type_event_field}
  /// When the generator runs.
  ///
  /// Defaults to [GenerationEvent.insert]; use
  /// [GenerationEvent.always] for values that must also refresh on update.
  /// {@endtemplate}
  final GenerationEvent event;

  /// {@template jetleaf_value_generation_type_constructor}
  /// Creates the meta-annotation.
  ///
  /// ### Parameters
  /// - [generator]: the `ValueGenerator` class to instantiate.
  /// - [event]: when to run it; defaults to [GenerationEvent.insert].
  /// {@endtemplate}
  const ValueGenerationType(this.generator, {this.event = GenerationEvent.insert});

  @override
  Type get annotationType => ValueGenerationType;

  @override
  List<Object?> equalizedProperties() => [generator, event];
}