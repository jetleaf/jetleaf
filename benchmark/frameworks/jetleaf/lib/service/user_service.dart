import 'package:jetleaf/jetleaf.dart';
import 'package:postgres/postgres.dart';

/// Performs the indexed primary-key read for `GET /api/v1/users/:id`.
@Service()
class UserService {
  final Pool<void> _pool;

  const UserService(this._pool);

  /// Returns the user row mapped to a JSON-friendly map, or `null` when the
  /// id does not exist.
  Future<Map<String, Object?>?> findById(int id) async {
    final result = await _pool.execute(
      'SELECT id, name, email, active FROM users WHERE id = \$1',
      parameters: [id],
    );
    if (result.isEmpty) return null;
    final row = result.first.toColumnMap();
    return {
      'id': (row['id'] as num).toInt(),
      'name': row['name'] as String?,
      'email': row['email'] as String?,
      'active': row['active'] as bool? ?? false,
    };
  }
}
