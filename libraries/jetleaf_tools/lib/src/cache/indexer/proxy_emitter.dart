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

import 'dart:io';

import '../../aot/aot_proxy_writer.dart';
import '../../aot/aot_data_proxy_writer.dart';
import '../../repository/validator/analysis_context_repository_source_validator.dart';
import 'declaration_builder.dart';
import 'file_discovery.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_proxy_emission_result}
/// Result of the proxy emission pass.
///
/// Carries the number of proxy classes written and the package name used to
/// generate them. A [written] value of `0` means the scan found no proxyable
/// component; it is not an error.
/// {@endtemplate}
class ProxyEmissionResult {
  /// Number of proxy classes written (0 when nothing was emitted).
  final int written;

  /// The package name read from `pubspec.yaml` (`unknown` when unreadable).
  final String packageName;

  /// {@macro jetleaf_tools_proxy_emission_result}
  const ProxyEmissionResult({required this.written, required this.packageName});
}

/// Reads the package name from `pubspec.yaml`.
///
/// Returns the first `name:` value found in [projectRoot]'s
/// `pubspec.yaml`, or [Constant.UNKNOWN_PACKAGE_NAME] when the file is
/// missing or has no `name:` entry. The value is used to build `package:`
/// URIs for the discovered sources and for the generated proxies.
String _packageNameFor(Directory projectRoot) {
  final pubspecFile = File('${projectRoot.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
  if (!pubspecFile.existsSync()) return Constant.UNKNOWN_PACKAGE_NAME;

  for (final line in pubspecFile.readAsLinesSync()) {
    if (line.trimLeft().startsWith('name:')) {
      return line.split(':').last.trim();
    }
  }
  return Constant.UNKNOWN_PACKAGE_NAME;
}

/// Emits `$$JLInterfaced$$` interceptable proxies for every
/// stereotype-annotated, proxyable component under [projectRoot].
///
/// This is the standalone proxy emission entry point (the `jl proxy`
/// command). It runs the same discovery and declaration pipeline as a full
/// build, but stops after writing the interceptor proxies:
///
/// 1. resolve the package name from `pubspec.yaml`;
/// 2. discover project and dependency sources through [FileDiscovery];
/// 3. build declarations through [DeclarationBuilder];
/// 4. emit proxies through [AotProxyWriter.emitProjectProxies], which purges
///    and regenerates `lib/_jetleaf/proxies/`.
///
/// **Parameters:**
/// - [projectRoot]: project root containing `lib/` and `pubspec.yaml`;
///   defaults to the current directory.
/// - [verbose]: stream scan/generation logs through `print` (defaults to off).
///
/// **Returns:** [ProxyEmissionResult] with the number of proxies written and
/// the resolved package name.
///
/// Tests are included in discovery. The call writes generated sources but does
/// not update the AOT registries or the runtime manifest; a full build is still
/// required for those.
Future<ProxyEmissionResult> emitProxiesForProject({
  Directory? projectRoot,
  bool verbose = false,
}) async {
  final root = projectRoot ?? Directory.current;
  final packageName = _packageNameFor(root);

  final discovery = FileDiscovery(root);
  final files = await discovery.discover(
    skipTests: false,
    packagesToExclude: [],
    packagesToScan: [],
    filesToExclude: [],
  );

  final components = await DeclarationBuilder().build(
    files: files,
    packageName: packageName,
  );

  final written = await AotProxyWriter().emitProjectProxies(
    projectRoot: root,
    packageName: packageName,
    log: verbose ? print : (_) {},
    components: components,
  );

  final dataWritten = await AotDataProxyWriter(
    validator: const AnalysisContextRepositorySourceValidator(),
  ).emitProjectDataProxies(
    projectRoot: root,
    packageName: packageName,
    log: verbose ? print : (_) {},
  );

  return ProxyEmissionResult(
    written: written + dataWritten,
    packageName: packageName,
  );
}