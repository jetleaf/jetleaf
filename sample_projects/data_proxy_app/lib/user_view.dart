/// Interface projection of [User].
///
/// The generator emits an implementation that wraps the entity and forwards
/// each getter by name.
abstract interface class UserView {
  /// Projected email.
  String? get email;

  /// Projected name.
  String? get name;
}
