/// Read-only view of key contracts wired into the running context.
abstract interface class WiringProbe {
  /// `default` or `custom`.
  String obtainMode();

  /// Injected components keyed by contract name.
  Map<String, Object> obtainComponents();
}

/// Concrete wiring probe.
final class PortalWiringProbe implements WiringProbe {
  final String _mode;
  final Map<String, Object> _components;

  /// Creates a probe.
  PortalWiringProbe(this._mode, Map<String, Object?> components)
      : _components = {
          for (final entry in components.entries)
            if (entry.value != null) entry.key: entry.value!,
        };

  @override
  String obtainMode() => _mode;

  @override
  Map<String, Object> obtainComponents() => Map.unmodifiable(_components);
}
