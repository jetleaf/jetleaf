// Runs without a server: it opens a private in-memory SQLite database, creates
// a table, inserts rows, queries them, and rolls a transaction back.
//
//   dart run example/main.dart

import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

Future<void> main() async {
  final client = SqliteDatabaseClient.open(SqliteConnectionConfig.inMemory());

  try {
    await client.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        price REAL NOT NULL,
        in_stock INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await client.execute(
      'INSERT INTO products (name, price, in_stock) VALUES (?, ?, ?)',
      parameters: ['Coffee', 9.5, true],
    );
    await client.execute(
      'INSERT INTO products (name, price, in_stock) VALUES (?, ?, ?)',
      parameters: ['Tea', 4.25, false],
    );

    print('Last inserted id: ${await client.getLastInsertId()}');

    final result = await client.query(
      'SELECT id, name, price, in_stock FROM products ORDER BY id',
    );
    print('Rows (${result.getLength()}):');
    for (final row in result.getRows()) {
      print('  $row');
    }

    // A transaction that is rolled back: the row never becomes visible.
    await client.beginTransaction();
    await client.execute(
      'INSERT INTO products (name, price) VALUES (?, ?)',
      parameters: ['Discarded', 1.0],
    );
    await client.rollbackTransaction();

    final afterRollback = await client.query('SELECT COUNT(*) AS total FROM products');
    print('Rows after rollback: ${afterRollback.getFirst()?['total']}');
  } finally {
    await client.close();
  }
}
