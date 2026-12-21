import 'dart:async';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/repository.dart' hide Repository;

import './user.dart';

/// Contract with two candidate pods; the generated one is `@Primary`.
@Repository('primaryRepository')
@Primary()
abstract interface class PrimaryRepository extends JetleafRepository<User, int> {
  /// Finds a user by email.
  Future<User?> findByEmail(String email);
}

/// Hand-written secondary candidate for [PrimaryRepository].
@Repository('secondaryRepository')
class SecondaryRepository extends JetleafRepository<User, int>
    implements PrimaryRepository {
  /// Returns `null` so the test can tell the implementations apart.
  @override
  Future<User?> findByEmail(String email) async => null;
}