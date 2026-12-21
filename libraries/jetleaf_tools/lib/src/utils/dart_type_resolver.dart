// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_dart_type_resolver_resolve_public_dart_type}
/// Resolves a public Dart platform type from a library URI and class name.
///
/// This utility is part of Jetleaf's reflective and generative runtime
/// type-resolution system. The AOT pipeline often holds metadata-level type
/// descriptors (for example `"dart:core"` plus `"List"`) and must turn them
/// back into real Dart [Type] objects for hint generation, runtime execution
/// or serialization.
///
/// ### Parameters
/// - [uri]: the library URI, either in colon form (`dart:core`) or the dotted
///   form used by some metadata (`dart.core`). Matching is by prefix, so a URI
///   with extra path segments still routes to its library.
/// - [className]: the type name to resolve within that library.
///
/// ### Returns
/// A matching Dart [Type] when recognized, otherwise `null`.
///
/// ### Behavior
/// - Private class names (starting with `_`) are rejected immediately with
///   `null`, regardless of library.
/// - Only a curated subset of SDK types is supported, limited to what Jetleaf
///   needs for runtime reflection; each supported library is delegated to one
///   of the `_resolve...PublicType` helpers.
/// - When [uri] matches a known library the helper's result is returned
///   directly, even if it is `null`; the `void` and `dynamic` fallbacks below
///   are therefore only reached for libraries that match nothing.
/// - Unknown libraries or unknown type names return `null` rather than
///   throwing.
///
/// ### Notes
/// The final fallbacks map the keywords `void` and `dynamic` to the [Void] and
/// [Dynamic] marker classes, so they resolve even without a `dart:core` URI.
/// This function is not intended for general-purpose type lookup.
///
/// ### Example
/// ```dart
/// resolvePublicDartType('dart:core', 'List');  // → List
/// resolvePublicDartType('dart:async', 'Stream'); // → Stream
/// resolvePublicDartType('dart:core', '_Hidden'); // → null
/// resolvePublicDartType('dart:fake', 'Foo');     // → null
/// ```
///
/// ### See Also
/// - [_resolveCorePublicType]
/// - [_resolveAsyncPublicType]
/// - [_resolveCollectionPublicType]
/// - [_resolveFfiPublicType]
/// {@endtemplate}
Type? resolvePublicDartType(String uri, String className) {

  // Skip all private classes
  if (className.startsWith('_')) {
    return null;
  }

  if (uri.startsWith(Constant.DART_CORE_LIBRARY) || uri.startsWith('dart.core')) {
    return _resolveCorePublicType(className);
  } else if (uri.startsWith(Constant.DART_ASYNC_LIBRARY) || uri.startsWith('dart.async')) {
    return _resolveAsyncPublicType(className);
  } else if (uri.startsWith('dart:collection') || uri.startsWith('dart.collection')) {
    return _resolveCollectionPublicType(className);
  } else if (uri.startsWith('dart:math') || uri.startsWith('dart.math')) {
    return _resolveMathPublicType(className);
  } else if (uri.startsWith('dart:convert') || uri.startsWith('dart.convert')) {
    return _resolveConvertPublicType(className);
  } else if (uri.startsWith('dart:io') || uri.startsWith('dart.io')) {
    return _resolveIoPublicType(className);
  } else if (uri.startsWith('dart:ffi') || uri.startsWith('dart.ffi')) {
    return _resolveFfiPublicType(className);
  } else if (uri.startsWith('dart:typed_data') || uri.startsWith('dart.typed_data')) {
    return _resolveTypedDataPublicType(className);
  }

  if (className == "void") {
    return Void;
  }

  if (className == "dynamic") {
    return Dynamic;
  }

  return null;
}

/// {@template jetleaf_tools_dart_type_resolver_resolve_core_public_type}
/// Resolves a subset of public types from `dart:core`.
///
/// Only the types used within Jetleaf's runtime analysis layer are supported:
/// the collection interfaces (`List`, `Set`, `Map`, `MapEntry`, `Iterable`,
/// `Iterator`), weak-reference and finalizer helpers, `Sink`, `Expando`,
/// `Comparable`, and `Pointer` (mapped to `dart:ffi`'s pointer).
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:core` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
///
/// ### Notes
/// `Pointer` is listed here even though it belongs to `dart:ffi`, because some
/// descriptors label it as a core type.
/// {@endtemplate}
Type? _resolveCorePublicType(String typeName) {
  switch (typeName) {
    case 'List': return List;
    case 'Set': return Set;
    case 'Map': return Map;
    case 'MapEntry': return MapEntry;
    case 'Iterable': return Iterable;
    case 'Iterator': return Iterator;
    case 'WeakReference': return WeakReference;
    case 'Finalizer': return Finalizer;
    case 'Sink': return Sink;
    case 'Expando': return Expando;
    case 'Comparable': return Comparable;
    case 'Pointer': return ffi.Pointer;
    default: return null;
  }
}

/// {@template jetleaf_tools_dart_type_resolver_resolve_async_public_type}
/// Resolves a subset of public types from `dart:async`.
///
/// Covers the asynchronous primitives Jetleaf reflects over: `Future`,
/// `Stream`, `FutureOr`, sinks (`EventSink`, `StreamSink`), consumers and
/// iterators, controllers (`StreamController`, `MultiStreamController`,
/// `SynchronousStreamController`), transformers, `Completer`, `StreamView` and
/// `ParallelWaitError`.
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:async` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
/// {@endtemplate}
Type? _resolveAsyncPublicType(String typeName) {
  switch (typeName) {
    case 'Future': return Future;
    case 'Stream': return Stream;
    case 'EventSink': return EventSink;
    case 'FutureOr': return FutureOr;
    case 'StreamConsumer': return StreamConsumer;
    case 'StreamController': return StreamController;
    case 'StreamSubscription': return StreamSubscription;
    case 'StreamTransformerBase': return StreamTransformerBase;
    case 'StreamSink': return StreamSink;
    case 'StreamTransformer': return StreamTransformer;
    case 'MultiStreamController': return MultiStreamController;
    case 'SynchronousStreamController': return SynchronousStreamController;
    case 'Completer': return Completer;
    case 'StreamIterator': return StreamIterator;
    case 'StreamView': return StreamView;
    case 'ParallelWaitError': return ParallelWaitError;
    default: return null;
  }
}

/// {@template jetleaf_tools_dart_type_resolver_resolve_collection_public_type}
/// Resolves public types from `dart:collection`.
///
/// Covers the collection variants the reflection layer may encounter: views
/// (`MapView`, `UnmodifiableMapView`, `UnmodifiableSetView`,
/// `UnmodifiableListView`), hash and linked structures (`HashMap`, `HashSet`,
/// `LinkedHashMap`, `LinkedHashSet`), tree structures (`SplayTreeMap`,
/// `SplayTreeSet`), queues (`Queue`, `ListQueue`, `DoubleLinkedQueue`), linked
/// lists, base classes (`MapBase`, `SetBase`, `ListBase`,
/// `UnmodifiableMapBase`) and `HasNextIterator`.
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:collection` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
/// {@endtemplate}
Type? _resolveCollectionPublicType(String typeName) {
  switch (typeName) {
    case 'MapView': return MapView;
    case 'SetBase': return SetBase;
    case 'LinkedHashSet': return LinkedHashSet;
    case 'LinkedHashMap': return LinkedHashMap;
    case 'DoubleLinkedQueue': return DoubleLinkedQueue;
    case 'HasNextIterator': return HasNextIterator;
    case 'SplayTreeMap': return SplayTreeMap;
    case 'SplayTreeSet': return SplayTreeSet;
    case 'LinkedListEntry': return LinkedListEntry;
    case 'LinkedList': return LinkedList;
    case 'UnmodifiableMapView': return UnmodifiableMapView;
    case 'UnmodifiableSetView': return UnmodifiableSetView;
    case 'UnmodifiableMapBase': return UnmodifiableMapBase;
    case 'MapBase': return MapBase;
    case 'ListQueue': return ListQueue;
    case 'HashSet': return HashSet;
    case 'ListBase': return ListBase;
    case 'HashMap': return HashMap;
    case 'Queue': return Queue;
    case 'UnmodifiableListView': return UnmodifiableListView;
    default: return null;
  }
}

/// {@template jetleaf_tools_dart_type_resolver_resolve_math_public_type}
/// Resolves geometry types from `dart:math`.
///
/// Supports the 2D coordinate and shape classes [Point], [Rectangle] and
/// [MutableRectangle]. Other `dart:math` types (random, trigonometric helpers,
/// intervals) are not reflected and return `null`.
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:math` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
/// {@endtemplate}
Type? _resolveMathPublicType(String typeName) {
  switch (typeName) {
    case 'Rectangle': return Rectangle;
    case 'Point': return Point;
    case 'MutableRectangle': return MutableRectangle;
    default: return null;
  }
}

/// {@template jetleaf_tools_dart_type_resolver_resolve_convert_public_type}
/// Resolves conversion-related types from `dart:convert`.
///
/// Supports the foundational codec types `Codec`, `Converter` and
/// `ChunkedConversionSink`, which are the ones Jetleaf needs when it reflects
/// over serialization pipelines. Concrete codecs such as `JsonCodec` are not
/// listed and return `null`.
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:convert` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
/// {@endtemplate}
Type? _resolveConvertPublicType(String typeName) {
  switch (typeName) {
    case 'Codec': return Codec;
    case 'Converter': return Converter;
    case 'ChunkedConversionSink': return ChunkedConversionSink;
    default: return null;
  }
}


/// {@template jetleaf_tools_dart_type_resolver_resolve_io_public_type}
/// Resolves a subset of public types from `dart:io`.
///
/// Only `ConnectionTask` is currently supported, the one `dart:io` type
/// required internally by Jetleaf. Every other I/O type (`File`, `Directory`,
/// `Socket`, ...) returns `null`; filesystem access in the tooling uses the
/// classes directly rather than through this resolver.
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:io` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
/// {@endtemplate}
Type? _resolveIoPublicType(String typeName) {
  switch (typeName) {
    case 'ConnectionTask': return ConnectionTask;
    default: return null;
  }
}

/// {@template jetleaf_tools_dart_type_resolver_resolve_ffi_public_type}
/// Resolves FFI interop types from `dart:ffi`.
///
/// Covers the low-level native integration surface Jetleaf may reference:
/// `Pointer`, `NativeFunction`, `Array`, `NativeCallable`, `VarArgs` and
/// `Native`. All are taken from the `ffi` import prefix, so they match the
/// types used elsewhere in this file.
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:ffi` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
///
/// ### Notes
/// `Pointer` is also handled by [_resolveCorePublicType]; the two entries are
/// deliberate because descriptors disagree about which library owns it.
/// {@endtemplate}
Type? _resolveFfiPublicType(String typeName) {
  switch (typeName) {
    case 'Pointer': return ffi.Pointer;
    case 'NativeFunction': return ffi.NativeFunction;
    case 'Array': return ffi.Array;
    case 'NativeCallable': return ffi.NativeCallable;
    case 'VarArgs': return ffi.VarArgs;
    case 'Native': return ffi.Native;
    default: return null;
  }
}

/// {@template jetleaf_tools_dart_type_resolver_resolve_typed_data_public_type}
/// Resolves typed-data types from `dart:typed_data`.
///
/// This layer is intentionally shallow: only `TypedDataList` is supported, the
/// one typed-data type Jetleaf may need to deserialize or reflect. Concrete
/// views such as `Uint8List` return `null`.
///
/// ### Parameters
/// - [typeName]: the class name from a `dart:typed_data` descriptor.
///
/// ### Returns
/// The corresponding [Type], or `null` when [typeName] is not in the curated
/// set.
/// {@endtemplate}
Type? _resolveTypedDataPublicType(String typeName) {
  switch (typeName) {
    case 'TypedDataList': return TypedDataList;
    default: return null;
  }
}