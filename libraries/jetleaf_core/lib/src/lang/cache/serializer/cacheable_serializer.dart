import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart';

part '_cache_serializer.dart';

/// {@template cache_serializer}
/// Binary serializer for [ClassDeclaration] and related cache types.
///
/// Uses a compact binary format with string deduplication via a string table.
/// All strings are stored once in a string table and referenced by uint16 index.
///
/// ### Payload layout
/// The stream starts with magic bytes (`JLBC`), a format version and a UTC
/// timestamp. It then carries the file manifest and the kind-tagged components,
/// followed by the optional asset, package, library, subclass and
/// annotated-method sections.
///
/// ### Compatibility
/// [deserialize] rejects bad magic bytes, the retired v1 format and any version
/// it does not know, so a stale cache fails loudly instead of being misread as
/// current data.
///
/// The serializer is the single source of truth for the on-disk cache format:
/// the writer (`CacheWriter`) and reader (`CacheableReader`) both go through
/// it, so a format change only has to be made here. The concrete
/// implementation lives in the `_cache_serializer.dart` part.
/// {@endtemplate}
abstract final class CacheableSerializer with EqualsAndHashCode {
  /// {@macro cache_serializer}
  ///
  /// Private so the contract cannot be instantiated; the singleton
  /// [CacheSerializer] is the only instance.
  const CacheableSerializer._();

  /// Serializes a list of [ClassDeclaration] and file entries to a compact binary format.
  ///
  /// [components] are the declarations to persist and [fileEntries] maps
  /// project-relative source paths to modification timestamps, forming the
  /// manifest used to prove a cache stale.
  ///
  /// The optional collections are persisted alongside the declarations:
  /// assets, packages, library metadata, the subclass graph and annotated
  /// methods. Each is written as its own section of the binary payload.
  ///
  /// Components are kind-tagged (class, enum, mixin) before their
  /// class-shaped payload, so the reader can consume the kind-specific
  /// extras without desynchronizing.
  ///
  /// Returns the encoded bytes; decoding is done by [deserialize].
  Uint8List serialize(
    List<ClassDeclaration> components,
    Map<String, int> fileEntries, {
    List<Asset> assets = const [],
    List<Package> packages = const [],
    List<IndexedLibraryMeta> libraries = const [],
    Map<String, List<String>> subclasses = const {},
    Map<String, List<Map<String, String>>> annotatedMethods = const {},
  });

  /// Deserializes binary data back into a [CacheDeserializationResult].
  ///
  /// Reverses [serialize], restoring the declarations, the file manifest,
  /// the timestamp and every optional index.
  ///
  /// Throws `BuildableCacheException` when [data] has bad magic bytes, uses the
  /// retired v1 format, or declares an unsupported version. Other malformed
  /// input can throw range or format errors. Callers that treat a corrupt cache
  /// as a cache miss are expected to catch the failure.
  CacheDeserializationResult deserialize(Uint8List data);

  /// The serializer is stateless, so every instance is equal.
  @override
  List<Object?> equalizedProperties() => [];
}

/// Singleton instance of [CacheableSerializer].
///
/// Stateless and constant; use this instead of constructing a serializer.
/// 
/// {@macro cache_serializer}
final CacheableSerializer CacheSerializer = _CacheableSerializer._();