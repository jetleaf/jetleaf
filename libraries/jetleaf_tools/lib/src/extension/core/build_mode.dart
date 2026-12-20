/// {@template jetleaf_build_mode}
/// The kind of build an extension is running in.
///
/// One build process has exactly one mode. Extensions read it through
/// `BuildContext.resolveMode()` and use it to choose output roots, to decide
/// which phases are meaningful and to switch between production, test, proxy
/// and development behaviour. `BuildContext.isForTests()` is the narrow
/// predicate derived from it: `DefaultBuildContext` returns `true` only for
/// [test].
///
/// The mode is metadata, not a phase: it does not change the order in which
/// phases run, only what extensions do inside them. `BuildContextBuilder`
/// starts with [build] and a caller selects another value explicitly.
///
/// ### See Also
/// - [BuildMode.build]
/// - [BuildMode.test]
/// - [BuildMode.proxy]
/// - [BuildMode.dev]
/// {@endtemplate}
enum BuildMode {
  /// {@template jetleaf_build_mode_build}
  /// A normal application build.
  ///
  /// This is the default: `BuildContextBuilder` initializes the mode to
  /// [build], so every tool that does not ask for something else produces the
  /// artifacts an application ships with. Extensions should treat it as the
  /// production path and avoid test-only or debug-only output here.
  ///
  /// ### See Also
  /// - [test]
  /// - [proxy]
  /// - [dev]
  /// {@endtemplate}
  build,

  /// {@template jetleaf_build_mode_test}
  /// A build of the test registry.
  ///
  /// It is the only mode with a dedicated predicate: `isForTests()` on
  /// `DefaultBuildContext` returns `true` exactly when the mode is [test].
  /// Extensions use it to include test-only components and to write to test
  /// output roots instead of the application's. The test tooling selects it
  /// through `BuildContextBuilder.setMode`.
  ///
  /// ### See Also
  /// - [build]
  /// {@endtemplate}
  test,

  /// {@template jetleaf_build_mode_proxy}
  /// A standalone proxy generation run.
  ///
  /// It marks a build whose purpose is proxy generation only, rather than a
  /// complete application build. No code in this package currently branches
  /// on [proxy]; an extension that cares must check for it itself.
  ///
  /// ### See Also
  /// - [build]
  /// - [dev]
  /// {@endtemplate}
  proxy,

  /// {@template jetleaf_build_mode_dev}
  /// A development or hot-reload generation run.
  ///
  /// It marks an interactive run where generated code is refreshed while the
  /// developer works, so extensions may favour speed over completeness or emit
  /// extra debug artifacts. No code in this package currently branches on
  /// [dev]; the mode stays [build] unless a caller explicitly selects this one.
  ///
  /// ### See Also
  /// - [build]
  /// - [proxy]
  /// {@endtemplate}
  dev,
}
