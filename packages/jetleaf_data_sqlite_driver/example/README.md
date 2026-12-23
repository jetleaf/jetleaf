# SQLite driver example

A self-contained example that runs against a private in-memory SQLite
database, so it needs no server and leaves nothing behind.

It opens a client, creates a `products` table, inserts rows with bound
parameters, queries them, prints the generated id, rolls a transaction back,
and closes the client.

```bash
dart run example/main.dart
```

Expected output shape (ids and formatting aside):

```text
Last inserted id: 2
Rows (2):
  {id: 1, name: Coffee, price: 9.5, in_stock: 1}
  {id: 2, name: Tea, price: 4.25, in_stock: 0}
Rows after rollback: 2
```
