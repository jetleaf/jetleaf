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
//
// Demonstrates both Supabase surfaces. It reads credentials from the
// environment, prints guidance and exits 0 when none are present, and only
// contacts Supabase when the matching variables are set.

import 'dart:io';

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_supabase/postgres.dart';
import 'package:jetleaf_data_supabase/postgrest.dart';

Future<void> main() async {
  final environment = Platform.environment;

  final config = SupabaseConfig(
    url: environment['SUPABASE_URL'] ?? '',
    anonKey:
        environment['SUPABASE_KEY'] ?? environment['SUPABASE_ANON_KEY'] ?? '',
    serviceKey: environment['SUPABASE_SERVICE_KEY'] ?? '',
    schema: environment['SUPABASE_SCHEMA'] ?? 'public',
    host: environment['SUPABASE_DB_HOST'] ?? '',
    port: int.tryParse(environment['SUPABASE_DB_PORT'] ?? '') ?? 5432,
    database: environment['SUPABASE_DB_NAME'] ?? 'postgres',
    username: environment['SUPABASE_DB_USER'] ?? 'postgres',
    password: environment['SUPABASE_DB_PASSWORD'] ?? '',
    ssl: (environment['SUPABASE_DB_SSL'] ?? 'true').toLowerCase() != 'false',
  );

  final hasRest = config.hasPostgrestCredentials();
  final hasPostgres = config.hasPostgresCredentials();

  if (!hasRest && !hasPostgres) {
    _printGuidance();
    return;
  }

  if (hasRest) {
    await _demoPostgrest(config, environment['SUPABASE_TABLE'] ?? 'todos');
  }

  if (hasPostgres) {
    await _demoPostgres(config);
  }
}

/// Shows the PostgREST document surface with a read-only query.
Future<void> _demoPostgrest(SupabaseConfig config, String table) async {
  stdout.writeln('PostgREST surface: reading up to five rows from "$table"');
  final client = SupabasePostgrestDatabaseClient(
    SupabasePostgrestGateway(config),
  );
  try {
    final rows = await client.findDocuments(table, const {}, limit: 5);
    stdout.writeln('  ${rows.length} row(s): $rows');
  } on DataAccessException catch (error) {
    stderr.writeln('  PostgREST demo failed: ${error.message}');
    exitCode = 1;
  } finally {
    await client.close();
  }
}

/// Shows the direct Postgres surface with a connection-scoped query.
Future<void> _demoPostgres(SupabaseConfig config) async {
  stdout.writeln(
    'Postgres surface: connecting to ${config.host}:${config.port}/${config.database}',
  );
  final factory = SupabasePostgresConnectionFactory(config);
  try {
    final lease = await factory.getConnection();
    try {
      final result = await lease.query(
        'SELECT current_database() AS database, version() AS version',
      );
      stdout.writeln('  ${result.getSingle()}');
    } finally {
      await lease.close();
    }
  } on DataAccessException catch (error) {
    stderr.writeln('  Postgres demo failed: ${error.message}');
    exitCode = 1;
  } finally {
    await factory.close();
  }
}

/// Explains which environment variables enable each surface.
void _printGuidance() {
  stdout.writeln('No Supabase credentials found; nothing to connect to.');
  stdout.writeln('');
  stdout.writeln('PostgREST surface:');
  stdout.writeln('  SUPABASE_URL      https://<ref>.supabase.co');
  stdout.writeln(
    '  SUPABASE_KEY      publishable/anon key (or SUPABASE_SERVICE_KEY)',
  );
  stdout.writeln('  SUPABASE_SCHEMA   optional, defaults to public');
  stdout.writeln(
    '  SUPABASE_TABLE    optional table to read, defaults to todos',
  );
  stdout.writeln('');
  stdout.writeln('Direct Postgres surface:');
  stdout.writeln(
    '  SUPABASE_DB_HOST      db.<ref>.supabase.co or <region>.pooler.supabase.com',
  );
  stdout.writeln(
    '  SUPABASE_DB_PORT      5432 direct/session, 6543 transaction pooler',
  );
  stdout.writeln('  SUPABASE_DB_NAME      defaults to postgres');
  stdout.writeln(
    '  SUPABASE_DB_USER      postgres, or postgres.<ref> for the pooler',
  );
  stdout.writeln('  SUPABASE_DB_PASSWORD  database password');
  stdout.writeln(
    '  SUPABASE_DB_SSL       defaults to true; set false only for an emulator',
  );
  stdout.writeln('');
  stdout.writeln('Set either group and run this example again.');
}
