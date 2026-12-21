import 'dart:async';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/repository.dart' hide Repository;

import './user.dart';

/// Contract that only exists when the `dev` profile is active.
@Repository('devRepository')
@Profile(['dev'])
abstract interface class DevRepository extends JetleafRepository<User, int> {
  /// Finds a user by email.
  Future<User?> findByEmail(String email);
}