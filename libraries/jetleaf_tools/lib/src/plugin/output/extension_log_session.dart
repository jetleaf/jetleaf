import 'package:jetleaf_core/logging.dart';

/// {@template jetleaf_tools_extension_log_options}
/// Parsed value of the `--show-extension-logs` build option.
///
/// The option controls whether log lines emitted by build extensions through
/// their [PluginContext] logger are echoed to the build output:
/// - absent, `=false` or an empty value: extension logs are hidden;
/// - `=true` (or the bare flag): every extension's logs are shown;
/// - `=<extensionId>`: only logs emitted while that extension runs are shown.
///
/// The flag is forwarded to the project-extension subprocess, so the same
/// filtering applies to extensions running in the project's own package
/// context.
/// {@endtemplate}
final class ExtensionLogOptions {
  /// {@template jetleaf_tools_extension_log_options_flag}
  /// Name of the build option, including its leading dashes.
  /// {@endtemplate}
  static const String flag = '--show-extension-logs';

  /// {@template jetleaf_tools_extension_log_options_enabled}
  /// Whether any extension log should be printed.
  /// {@endtemplate}
  final bool enabled;

  /// {@template jetleaf_tools_extension_log_options_extension_id}
  /// When set, only logs from this extension id are printed.
  ///
  /// `null` means "every extension" once [enabled] is true.
  /// {@endtemplate}
  final String? extensionId;

  const ExtensionLogOptions._(this.enabled, this.extensionId);

  /// {@template jetleaf_tools_extension_log_options_disabled}
  /// Options that hide every extension log.
  /// {@endtemplate}
  const ExtensionLogOptions.disabled() : enabled = false, extensionId = null;

  /// {@template jetleaf_tools_extension_log_options_from_arguments}
  /// Reads the option from raw [args].
  ///
  /// Later occurrences replace earlier ones; `--show-extension-logs` with no
  /// value is treated as `true`. Unknown values are treated as an extension id.
  /// {@endtemplate}
  factory ExtensionLogOptions.fromArguments(List<String> args) {
    var options = const ExtensionLogOptions.disabled();
    for (final arg in args) {
      if (arg == flag) {
        options = const ExtensionLogOptions._(true, null);
      } else if (arg.startsWith('$flag=')) {
        final value = arg.substring(flag.length + 1).trim();
        if (value.isEmpty || value == 'true') {
          options = const ExtensionLogOptions._(true, null);
        } else if (value == 'false') {
          options = const ExtensionLogOptions.disabled();
        } else {
          options = ExtensionLogOptions._(true, value);
        }
      }
    }
    return options;
  }

  /// {@template jetleaf_tools_extension_log_options_shows}
  /// Whether logs emitted while [extensionId] is running should be printed.
  /// {@endtemplate}
  bool shows(String extensionId) => enabled && (this.extensionId == null || this.extensionId == extensionId);
}

/// {@template jetleaf_tools_extension_log_listener}
/// [LoggingListener] that attributes log lines to the extension currently
/// running and prints the ones selected by [ExtensionLogOptions].
///
/// Extensions share one logger per build, so attribution is done by the host:
/// it sets [activeExtensionId] before invoking an extension and clears it
/// afterwards. Because extensions run sequentially, the active id always
/// identifies the source of a log line.
/// {@endtemplate}
final class ExtensionLogListener extends LoggingListener {
  /// {@template jetleaf_tools_extension_log_listener_options}
  /// Filter applied to every log line.
  /// {@endtemplate}
  final ExtensionLogOptions options;

  /// {@template jetleaf_tools_extension_log_listener_active}
  /// Id of the extension whose code is currently running, if any.
  ///
  /// Set by the host before invoking an extension and cleared afterwards.
  /// {@endtemplate}
  String? activeExtensionId;

  /// {@template jetleaf_tools_extension_log_listener_constructor}
  /// Creates a listener for [options].
  /// {@endtemplate}
  ExtensionLogListener(this.options) : super(name: 'extensions');

  @override
  void onLog(
    LogLevel level,
    dynamic message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final extensionId = activeExtensionId;
    if (extensionId == null || !options.shows(extensionId)) return;

    final buffer = StringBuffer('    [$extensionId][${level.name}] $message');
    if (error != null) buffer.write(' ($error)');
    print(buffer.toString());
    if (stackTrace != null) print(stackTrace);
  }
}

/// {@template jetleaf_tools_attach_extension_logging}
/// Attaches an [ExtensionLogListener] to [logger] when [args] enable it.
///
/// Returns the listener so the caller can set [ExtensionLogListener.activeExtensionId]
/// around each extension invocation, or `null` when extension logging is off.
/// {@endtemplate}
ExtensionLogListener? attachExtensionLogging(Log logger, List<String> args) {
  final options = ExtensionLogOptions.fromArguments(args);
  if (!options.enabled) return null;

  final listener = ExtensionLogListener(options);
  logger.logListener = listener;
  return listener;
}
