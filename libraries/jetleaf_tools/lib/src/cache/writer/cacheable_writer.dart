import 'dart:io';

import 'package:jetleaf_core/lang.dart';

import '../../utils/jetleaf_json.dart';
import '../scanner/cache_models.dart';
import '../scanner/cacheable_scanner.dart';
import '../source_manifest.dart';

part '_cacheable_writer.dart';

/// {@template jetleaf_tools_cacheable_writer_contract}
/// Write-side facade of the cache scanner hierarchy.
///
/// [CacheableScanner] defines both the write and the read contract. This type
/// narrows it for callers that only persist a scan result, so they depend on
/// the write surface rather than the whole scanner hierarchy:
///
/// - [CacheableScanner.write] refreshes the JSON side indexes (packages,
///   assets, subclass graph, annotated methods, runtime hints) and returns a
///   summary with empty components.
/// - [CacheableScanner.writeWithComponents] additionally writes the binary
///   component cache and the fingerprint file.
///
/// The concrete instance is created by [CacheWriter]. The matching read path
/// is [CacheableReader].
/// {@endtemplate}
abstract final class CacheableWriter implements CacheableScanner {}

/// Factory function to create a [_CacheableWriter].
///
/// Returns the final writer of the scanner hierarchy, typed as
/// [CacheableWriter] so callers depend only on the write contract.
///
/// [projectRoot] is the project directory that owns the `.jetleaf` workspace;
/// every cache path is resolved from it.
/// 
/// {@macro jetleaf_tools_cacheable_writer_contract}
CacheableWriter CacheWriter(Directory projectRoot) =>  _CacheableWriter(projectRoot);