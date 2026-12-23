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

import 'package:jetleaf_data_postgres_driver/postgres.dart';

/// Runs a small round trip against a PostgreSQL server described by
/// `POSTGRES_*` environment variables.
///
/// With no variables set it prints how to configure the example and exits
/// successfully without opening a connection. Otherwise it connects, runs a
/// simple query and prints every returned row.
Future<void> main() async {
  final environment = Platform.environment;
  final host = environment['POSTGRES_HOST'];
  final database = environment['POSTGRES_DATABASE'];
  final username = environment['POSTGRES_USERNAME'] ?? environment['POSTGRES_USER'];
  final password = environment['POSTGRES_PASSWORD'];

  if (host == null && database == null && username == null) {
    stdout.writeln('No PostgreSQL connection configured.');
    stdout.writeln('Set one or more of these environment variables and run again:');
    stdout.writeln('  POSTGRES_HOST      server host (default: localhost)');
    stdout.writeln('  POSTGRES_PORT      server port (default: 5432)');
    stdout.writeln('  POSTGRES_DATABASE  database name (default: postgres)');
    stdout.writeln('  POSTGRES_USERNAME  role (default: postgres)');
    stdout.writeln('  POSTGRES_PASSWORD  password (default: none)');
    stdout.writeln('  POSTGRES_SSL_MODE  disable | require | verifyFull');
    return;
  }

  final config = PostgresConnectionConfig(
    host: host ?? 'localhost',
    port: int.tryParse(environment['POSTGRES_PORT'] ?? '') ?? 5432,
    database: database ?? 'postgres',
    username: username ?? 'postgres',
    password: password,
    sslMode: _sslMode(environment['POSTGRES_SSL_MODE']),
  );

  final client = PostgresDatabaseClient(config);
  try {
    final result = await client.query(
      r'SELECT 1 AS one, current_database() AS database, now() AS now',
    );
    stdout.writeln('Connected to ${config.getHost()}:${config.getPort()}/${config.getDatabase()}');
    for (final row in result.getRows()) {
      stdout.writeln(row);
    }
  } finally {
    await client.close();
  }
}

/// Resolves `POSTGRES_SSL_MODE` to a [PostgresSslMode], defaulting to
/// [PostgresSslMode.disable] for an unset or unknown value.
PostgresSslMode _sslMode(String? raw) {
  final value = raw?.trim().toLowerCase();
  for (final mode in PostgresSslMode.values) {
    if (mode.name.toLowerCase() == value) return mode;
  }
  return PostgresSslMode.disable;
}
