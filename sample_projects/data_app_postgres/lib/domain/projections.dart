// sample_projects/data_app_postgres/lib/domain/projections.dart

/// DTO projection of `AppUser`.
///
/// The generated repository constructs it from entity getters whose names
/// match the constructor parameters.
class UserSummary {
  final String? email;
  final String? displayName;

  const UserSummary(this.email, this.displayName);

  @override
  String toString() => 'UserSummary($email, $displayName)';
}

/// Interface projection of `AppUser`.
///
/// The generator emits an implementation that wraps the entity and forwards
/// each getter by name.
abstract interface class UserView {
  String? get email;

  String? get displayName;
}
