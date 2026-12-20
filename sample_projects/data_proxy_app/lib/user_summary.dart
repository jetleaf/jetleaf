/// DTO projection of [User].
///
/// The generated repository constructs it from entity getters whose names
/// match the constructor parameters.
class UserSummary {
  /// Projected email.
  final String? email;

  /// Projected name.
  final String? name;

  /// Creates a summary.
  const UserSummary(this.email, this.name);
}
