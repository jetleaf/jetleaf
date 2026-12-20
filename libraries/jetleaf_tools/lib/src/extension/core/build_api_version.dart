import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_build_api_version_range}
/// Inclusive range of build-extension SPI versions.
///
/// The host advertises one version and every extension declares the range it
/// supports. A version outside the range is a hard build error with both
/// versions and the extension id in the message.
///
/// Equality and `hashCode` come from [EqualsAndHashCode] over
/// [equalizedProperties], so two ranges with the same bounds are equal.
///
/// ### See Also
/// - [BuildApiVersion]
/// - [BuildApiVersionRange.includes]
/// {@endtemplate}
final class BuildApiVersionRange with EqualsAndHashCode {
  /// {@template jetleaf_build_api_version_range_minimum}
  /// The lowest SPI version this range accepts, inclusive.
  ///
  /// [includes] compares against it with `>=`, so a host implementing exactly
  /// this version is compatible. It is also reported as `minimumVersion` when
  /// the version check fails.
  ///
  /// ### See Also
  /// - [maximum]
  /// - [includes]
  /// {@endtemplate}
  final int minimum;

  /// {@template jetleaf_build_api_version_range_maximum}
  /// The highest SPI version this range accepts, inclusive.
  ///
  /// [includes] compares against it with `<=`, so a host implementing exactly
  /// this version is compatible. It is also reported as `maximumVersion` when
  /// the version check fails.
  ///
  /// ### See Also
  /// - [minimum]
  /// - [includes]
  /// {@endtemplate}
  final int maximum;

  /// {@template jetleaf_build_api_version_range_constructor}
  /// Creates an inclusive range from [minimum] to [maximum].
  ///
  /// Both bounds are required and stored as given; the constructor does not
  /// reorder or validate them. A range where `minimum > maximum` accepts no
  /// version, which is a configuration mistake rather than an error here, so
  /// callers should keep `minimum <= maximum`.
  ///
  /// ### Parameters
  /// - [minimum]: lowest accepted version, inclusive.
  /// - [maximum]: highest accepted version, inclusive.
  ///
  /// ### Example
  /// ```dart
  /// const range = BuildApiVersionRange(minimum: 1, maximum: 1);
  /// range.includes(1); // true
  /// range.includes(2); // false
  /// ```
  /// {@endtemplate}
  const BuildApiVersionRange({
    required this.minimum,
    required this.maximum,
  });

  /// {@template jetleaf_build_api_version_range_includes}
  /// Whether [version] lies inside this range.
  ///
  /// Both bounds are inclusive: it is `true` when
  /// `minimum <= version <= maximum`. The host calls it once per extension
  /// before running anything; a `false` result becomes a
  /// `BuildExtensionUnsupportedApiVersionException` carrying the extension id,
  /// the host version and both bounds.
  ///
  /// ### Parameters
  /// - [version]: the SPI version to test, normally the host's
  ///   `BuildContext.readApiVersion()`.
  ///
  /// ### Returns
  /// `true` when the version is accepted, `false` otherwise. For an inverted
  /// range (`minimum > maximum`) it is always `false`.
  /// {@endtemplate}
  bool includes(int version) => version >= minimum && version <= maximum;

  @override
  List<Object?> equalizedProperties() => [minimum, maximum];
}

/// {@template jetleaf_build_api_version}
/// Versions of the build extension SPI implemented by `jetleaf_tools`.
///
/// The SPI is the contract between the build host and extensions: what an
/// extension may call on `BuildContext` and how the host invokes it. It is
/// additive within a major version, so new capabilities raise [CURRENT]
/// without breaking extensions that declare an older range. Breaking changes
/// bump [CURRENT] and [CURRENT_RANGE].
///
/// ### See Also
/// - [BuildApiVersionRange]
/// {@endtemplate}
abstract final class BuildApiVersion {
  /// {@template jetleaf_build_api_version_current}
  /// The SPI version implemented by this host.
  ///
  /// It is a single integer: the SPI is additive within a major version and a
  /// breaking change bumps this value. It is the version validated against
  /// every extension's supported range and exposed to extensions through
  /// `BuildContext.readApiVersion()`.
  ///
  /// ### See Also
  /// - [CURRENT_RANGE]
  /// - [BuildApiVersionRange]
  /// {@endtemplate}
  static const int CURRENT = 1;

  /// {@template jetleaf_build_api_version_current_range}
  /// The range supported by this host, used as the default extension range.
  ///
  /// It currently spans exactly [CURRENT] (`minimum == maximum == 1`), so an
  /// extension must be built for version 1 to load. `AbstractBuildExtension`
  /// returns it from `readSupportedApiVersions`; an extension that also accepts
  /// older or newer versions can widen the range.
  ///
  /// ### See Also
  /// - [CURRENT]
  /// - [BuildApiVersionRange]
  /// {@endtemplate}
  static const BuildApiVersionRange CURRENT_RANGE = BuildApiVersionRange(
    minimum: 1,
    maximum: 1,
  );
}
