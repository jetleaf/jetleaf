// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'dart:io';

import 'package:jetleaf_data_mysql_driver/mysql.dart';

/// Minimal runnable MySQL example.
///
/// It reads `MYSQL_*` environment variables. When none are set it prints how
/// to configure them and returns with exit code `0`; otherwise it connects,
/// runs one query, prints the server version and closes the connection. A
/// connection or query failure sets a non-zero exit code.
Future<void> main() async {
  final environment = Platform.environment;
  final hasConfiguration = [
    'MYSQL_HOST',
    'MYSQL_DATABASE',
    'MYSQL_USER',
    'MYSQL_PASSWORD',
  ].any((key) => (environment[key] ?? '').trim().isNotEmpty);

  if (!hasConfiguration) {
    stdout.writeln('No MySQL configuration found.');
    stdout.writeln(
      'Set at least one of the following environment variables to run this example:',
    );
    stdout.writeln('  MYSQL_HOST      server host (default: localhost)');
    stdout.writeln('  MYSQL_PORT      server port (default: 3306)');
    stdout.writeln('  MYSQL_DATABASE  default schema');
    stdout.writeln('  MYSQL_USER      login user');
    stdout.writeln('  MYSQL_PASSWORD  login password');
    stdout.writeln('  MYSQL_SECURE    true to require TLS');
    return;
  }

  final config = MySqlConnectionConfig.fromEnvironment(environment);
  MySqlDatabaseClient? client;
  try {
    client = await MySqlDatabaseClient.connect(config);
    final result = await client.query(
      'SELECT VERSION() AS version, DATABASE() AS current_database',
    );
    final row = result.getFirst();

    stdout.writeln('Connected to ${config.getHost()}:${config.getPort()}');
    stdout.writeln('  server version:   ${row?['version']}');
    stdout.writeln('  current database: ${row?['current_database']}');
  } on Object catch (error) {
    stderr.writeln('Could not query MySQL: $error');
    exitCode = 1;
  } finally {
    await client?.close();
  }
}
