import 'dart:collection';

import 'package:jetleaf_core/lang.dart' show AssetBuilder, AssetPathResource, PriorityOrdered, Ordered, PackageNames, Class;
import 'package:jetleaf_core/pod.dart' show SmartInitializingSingleton;

import '../aware.dart';
import 'base/application_context.dart';

/// {@template discoverable_asset_builder}
/// A [AssetBuilder] that tries each registered builder in order and falls back
/// to a default [AssetBuilder] when none resolve the asset.
///
/// This allows users to provide custom [AssetBuilder] implementations that are
/// tried before the framework's default asset resolution strategy. The fallback
/// ensures that assets are never left unresolved — if no custom builder succeeds,
/// the default path resource will attempt resolution via the runtime asset registry
/// and file system.
///
/// ### Resolution Order
/// 1. Each registered [AssetBuilder] is invoked via [build(String)] in registration order.
/// 2. If a builder returns a non-null [AssetPathResource] that [exists()], it is returned immediately.
/// 3. If all builders fail (return null or a non-existing resource), the default
///    [AssetBuilder] is attempted as a last resort.
///
/// ### Example
/// ```dart
/// final builder = DiscoverableAssetBuilder();
/// final asset = builder.build('templates/page.html');
///
/// // If a custom builder was registered and succeeded, the asset comes from that builder.
/// // Otherwise, the default asset path resource resolution is used.
/// ```
/// {@endtemplate}
final class DiscoverableAssetBuilder implements AssetBuilder, SmartInitializingSingleton, PriorityOrdered, ApplicationContextAware {
  /// Static reference to the [Class] for this builder, used for pod registration.
  static final Class<DiscoverableAssetBuilder> CLASS = Class<DiscoverableAssetBuilder>(null, PackageNames.CORE);

  /// {@template discoverable_asset_builder.pod_name}
  /// The pod name used to register this builder in the application context.
  ///
  /// This constant is used by the [AnnotationConfigApplicationContext] to register
  /// the [DiscoverableAssetBuilder] as an [AssetBuilder] pod during context setup.
  /// {@endtemplate}
  static final String POD_NAME = "jetleaf.assetBuilder.discoverableAssetBuilder";

  /// {@template elmp_application_context}
  /// The current [ApplicationContext] for this processor.
  ///
  /// Injected via [ApplicationContextAware.setApplicationContext].
  /// Used to discover other [AssetBuilder] pods registered in the context.
  /// {@endtemplate}
  late ApplicationContext _applicationContext;

  /// Registered asset builders, tried in order during [build(String)].
  List<AssetBuilder> _builders = [];

  /// Default builder used as fallback when no custom builder succeeds.
  final AssetBuilder _defaultBuilder = AssetBuilder();

  /// {@macro discoverable_asset_builder}
  DiscoverableAssetBuilder();

  /// Attempts to build an asset by trying each registered builder in order,
  /// then falling back to the default [AssetBuilder].
  ///
  /// For each builder in [_builders], [build(String)] is called. If the result
  /// is non-null and [exists()], that result is returned immediately.
  /// If all builders fail, the [_defaultBuilder] is attempted.
  ///
  /// @param template the template path or identifier to resolve
  /// @return an [AssetPathResource] representing the resolved asset
  @override
  AssetPathResource build(String template) {
    // Try each registered asset builder in registration order
    for (final builder in _builders) {
      try {
        final result = builder.build(template);
        if (result.exists() && result.tryGet() != null) {
          return result;
        }
      } catch (_) {
        // Builder failed — try the next one
      }
    }

    // Fallback to the default asset path resource
    return _defaultBuilder.build(template);
  }

  @override
  List<Object?> equalizedProperties() => [DiscoverableAssetBuilder];

  @override
  int getOrder() => Ordered.LOWEST_PRECEDENCE;

  @override
  String getPackageName() => PackageNames.CORE;

  @override
  Future<void> onSingletonReady() async {
    // Discover all [AssetBuilder] pods already registered in the context
    final pods = await _applicationContext.getPodsOf(AssetBuilder.CLASS, allowEagerInit: true);

    if (pods.isNotEmpty) {
      _builders = UnmodifiableListView(pods.values.cast<AssetBuilder>());
    }
  }

  @override
  void setApplicationContext(ApplicationContext applicationContext) {
    _applicationContext = applicationContext;
  }
}