// sample_projects/data_app/lib/data_application.dart

import 'package:jetleaf/jetleaf.dart';

import 'domain/repositories.dart';
import 'user_service.dart';

/// A normal Jetleaf application: one starter class with its dependencies
/// injected by the container.
@JetleafApplicationStarter()
class DataApplication implements CommandLineRunner {
  final UserService _users;
  final NamedRecordRepository _namedRecords;

  DataApplication(this._users, this._namedRecords);

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final created = await _users.register('new@example.com', 'New User');
    print('Created user: ${created.id}');

    final found = await _users.findByEmail('proxy@example.com');
    print('Found user: ${found?.email}');

    final older = await _users.olderThan(10);
    print('Users older than 10: ${older.length}');

    final named = await _namedRecords.byLabel('missing');
    print('Named query rows: ${named.length}');

  }
}