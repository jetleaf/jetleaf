// test/persistence/collection_unit_of_work_test.dart
//
// Unit-of-work collection semantics: element collections, join tables,
// one-to-many foreign keys, cascade ordering, repeated flush and rollback.
// The fake client records every statement, so the tests assert that a flush
// writes deltas instead of deleting and reinserting whole collections.

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';
import '../support/fake_database_client.dart';
import 'managed_collection_entities.dart';

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadataRegistry registry;
  late EntityMetadata<TestAuthor> authorMetadata;
  late EntityMetadata<TestBook> bookMetadata;
  late EntityMetadata<TestLibrary> libraryMetadata;
  late EntityMetadata<TestNode> nodeMetadata;
  late EntityMetadata<TestPlace> placeMetadata;

  setUp(() {
    registry = EntityMetadataRegistry.instance;
    authorMetadata = registry.get<TestAuthor>();
    bookMetadata = registry.get<TestBook>();
    libraryMetadata = registry.get<TestLibrary>();
    nodeMetadata = registry.get<TestNode>();
    placeMetadata = registry.get<TestPlace>();
  });

  ConfigurablePersistenceContext newContext() =>
      DefaultPersistenceContext(metadataRegistry: registry);

  TestLibrary managedLibrary(
    ConfigurablePersistenceContext context, {
    List<String> tags = const [],
    Set<String> codes = const {},
    Map<String, String> labels = const {},
    List<TestBook> books = const [],
  }) {
    final library = TestLibrary()..id = 'lib-1'..name = 'Main';
    library.tags = [...tags];
    library.codes = {...codes};
    library.labels = {...labels};
    library.books = [...books];
    context.attachLoaded(libraryMetadata, library);
    return library;
  }

  TestBook book(String id, {String? title}) => TestBook()
    ..id = id
    ..title = title ?? id;

  TestAuthor managedAuthor(ConfigurablePersistenceContext context) {
    final author = TestAuthor()..id = 'author-1';
    context.attachLoaded(authorMetadata, author);
    return author;
  }

  SimpleJetleafRepository<TestLibrary, String> libraryRepository(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestLibrary, String>(libraryMetadata, client, const SqliteDialect());

  SimpleJetleafRepository<TestBook, String> bookRepository(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestBook, String>(bookMetadata, client, const SqliteDialect());

  SimpleJetleafRepository<TestAuthor, String> authorRepository(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestAuthor, String>(authorMetadata, client, const SqliteDialect());

  Iterable<RecordedStatement> tableStatements(FakeDatabaseClient client, String table) => client.recorded
      .where((statement) => statement.sql.toLowerCase().contains(table.toLowerCase()));

  Iterable<RecordedStatement> kindStatements(
    FakeDatabaseClient client,
    String table,
    String kind,
  ) =>
      tableStatements(client, table).where(
        (statement) => statement.sql.trimLeft().toUpperCase().startsWith(kind),
      );

  Iterable<RecordedStatement> deleteStatements(FakeDatabaseClient client, String table) =>
      kindStatements(client, table, 'DELETE');

  Iterable<RecordedStatement> insertStatements(FakeDatabaseClient client, String table) =>
      kindStatements(client, table, 'INSERT');

  Iterable<RecordedStatement> updateStatements(FakeDatabaseClient client, String table) =>
      kindStatements(client, table, 'UPDATE');

  group('element collection deltas', () {
    test('a List writes only inserted and removed rows', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, tags: ['a', 'b']);
        library.tags
          ..remove('a')
          ..add('c');

        await repository.flush();
      });

      final deletes = deleteStatements(client, 'test_library_tags').toList();
      final inserts = insertStatements(client, 'test_library_tags').toList();

      expect(deletes, hasLength(1));
      expect(deletes.single.parameters, ['lib-1', 'a']);
      expect(inserts, hasLength(1));
      expect(inserts.single.parameters, ['lib-1', 'c']);
      expect(
        deleteStatements(client, 'test_library_tags').where((s) => s.parameters.length == 1),
        isEmpty,
        reason: 'the untouched element b must not be deleted',
      );
    });

    test('a Set is diffed without order sensitivity', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, codes: {'x', 'y'});
        library.codes
          ..remove('x')
          ..add('z');

        await repository.flush();
      });

      expect(deleteStatements(client, 'test_library_codes').single.parameters, ['lib-1', 'x']);
      expect(insertStatements(client, 'test_library_codes').single.parameters, ['lib-1', 'z']);
    });

    test('a Map updates changed values, deletes removed keys and inserts new keys', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, labels: {'a': '1', 'b': '2'});
        library.labels
          ..remove('a')
          ..['b'] = '3'
          ..['c'] = '4';

        final changes = context.getCollectionChanges();
        expect(changes, hasLength(1));
        expect(changes.single.getRemovedEntries().single.key, 'a');
        expect(changes.single.getUpdatedEntries().single.getKey(), 'b');
        expect(changes.single.getAddedEntries().single.key, 'c');

        await repository.flush();
      });

      expect(deleteStatements(client, 'test_library_labels').single.parameters, ['lib-1', 'a']);
      expect(updateStatements(client, 'test_library_labels').single.parameters, ['3', 'lib-1', 'b']);
      expect(insertStatements(client, 'test_library_labels').single.parameters, ['lib-1', 'c', '4']);
    });

    test('a reordered List writes no rows but is acknowledged', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, tags: ['a', 'b']);
        library.tags
          ..clear()
          ..addAll(['b', 'a']);

        final changes = context.getCollectionChanges();
        expect(changes, hasLength(1));
        expect(changes.single.isReordered(), isTrue);
        expect(changes.single.getAdded(), isEmpty);
        expect(changes.single.getRemoved(), isEmpty);

        await repository.flush();
      });

      expect(tableStatements(client, 'test_library_tags'), isEmpty);
    });

    test('a duplicated List element keeps its remaining multiplicity', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, tags: ['a', 'a']);
        library.tags.removeAt(0);

        await repository.flush();
      });

      expect(deleteStatements(client, 'test_library_tags').single.parameters, ['lib-1', 'a']);
      expect(insertStatements(client, 'test_library_tags').single.parameters, ['lib-1', 'a']);
    });

    test('a repeated flush writes nothing new', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, tags: ['a']);
        library.tags.add('b');
        await repository.flush();

        final recorded = client.recorded.length;
        await repository.flush();
        expect(client.recorded, hasLength(recorded));
      });
    });

    test('a direct save still rewrites the collection', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final library = TestLibrary()..id = 'lib-1'..tags = ['a'];

      await repository.save(library);

      expect(
        deleteStatements(client, 'test_library_tags').where((s) => s.parameters.length == 1),
        hasLength(1),
        reason: 'a direct save rewrites the whole collection',
      );
      expect(insertStatements(client, 'test_library_tags'), hasLength(1));
    });
  });

  group('join table deltas', () {
    test('the owning side inserts and deletes only changed links', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();
      final removed = book('b1');
      final kept = book('b2');
      final added = book('b3');

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, books: [removed, kept]);
        library.books
          ..remove(removed)
          ..add(added);

        await repository.flush();
      });

      final deletes = deleteStatements(client, 'test_library_books').toList();
      final inserts = insertStatements(client, 'test_library_books').toList();

      expect(deletes, hasLength(1));
      expect(deletes.single.parameters, ['lib-1', 'b1']);
      expect(inserts, hasLength(1));
      expect(inserts.single.parameters, ['lib-1', 'b3']);
      expect(
        deleteStatements(client, 'test_library_books').where((s) => s.parameters.length == 1),
        isEmpty,
        reason: 'the whole collection must not be rewritten',
      );
    });

    test('the inverse side swaps the join columns', () async {
      final client = FakeDatabaseClient();
      final repository = bookRepository(client);
      final context = newContext();
      final first = TestLibrary()..id = 'lib-1';
      final second = TestLibrary()..id = 'lib-2';

      await PersistenceContextHolder.run(context, () async {
        final managed = book('b1');
        managed.libraries = [first];
        context.attachLoaded(bookMetadata, managed);

        managed.libraries
          ..remove(first)
          ..add(second);

        await repository.flush();
      });

      final deletes = deleteStatements(client, 'test_library_books').toList();
      final inserts = insertStatements(client, 'test_library_books').toList();

      expect(deletes.single.parameters, ['b1', 'lib-1']);
      expect(inserts.single.parameters, ['b1', 'lib-2']);
    });

    test('removing and re-adding the same target writes nothing', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();
      final target = book('b1');

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context, books: [target]);
        library.books
          ..remove(target)
          ..add(target);

        await repository.flush();
      });

      expect(tableStatements(client, 'test_library_books'), isEmpty);
    });

    test('duplicate targets produce one insert', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();
      final target = book('b1');

      await PersistenceContextHolder.run(context, () async {
        final library = managedLibrary(context);
        library.books
          ..add(target)
          ..add(target);

        await repository.flush();
      });

      expect(insertStatements(client, 'test_library_books'), hasLength(1));
    });
  });

  group('one-to-many semantics', () {
    test('an added child is inserted with the owner foreign key', () async {
      final client = FakeDatabaseClient();
      final repository = authorRepository(client);
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final author = managedAuthor(context);
        final child = TestBook()..title = 'New';
        author.books.add(child);

        await repository.flush();

        final insert = insertStatements(client, 'test_books').single;
        expect(insert.parameters, contains('author-1'));
      });
    });

    test('orphan removal deletes a removed child', () async {
      final client = FakeDatabaseClient();
      final repository = authorRepository(client);
      final context = newContext();
      final child = book('book-1');

      await PersistenceContextHolder.run(context, () async {
        final author = managedAuthor(context);
        author.books = [child];
        // Re-capture after the collection was populated.
        context.attachLoaded(authorMetadata, author);

        author.books.clear();
        await repository.flush();

        expect(context.contains(child), isFalse);
      });

      expect(
        deleteStatements(client, 'test_books').where(
          (statement) => RegExp(r'^DELETE FROM "test_books" WHERE').hasMatch(statement.sql),
        ),
        hasLength(1),
      );
    });

    test('a removed child without orphan removal clears its foreign key', () async {
      final client = FakeDatabaseClient();
      final repository = authorRepository(client);
      final context = newContext();
      final child = book('book-1');

      await PersistenceContextHolder.run(context, () async {
        final author = managedAuthor(context);
        child.editor = author;
        author.drafts = [child];
        context.attachLoaded(authorMetadata, author);

        author.drafts.clear();
        await repository.flush();
      });

      final update = updateStatements(client, 'test_books').single;
      expect(update.parameters, contains(null));
      expect(deleteStatements(client, 'test_books'), isEmpty);
    });

    test('a reordered child list writes no foreign keys', () async {
      final client = FakeDatabaseClient();
      final repository = authorRepository(client);
      final context = newContext();
      final first = book('book-1');
      final second = book('book-2');

      await PersistenceContextHolder.run(context, () async {
        final author = managedAuthor(context);
        author.books = [first, second];
        context.attachLoaded(authorMetadata, author);

        author.books
          ..clear()
          ..addAll([second, first]);

        final changes = context.getCollectionChanges();
        expect(changes.single.isReordered(), isTrue);

        await repository.flush();
      });

      expect(client.recorded, isEmpty);
    });
  });

  group('dirty checking', () {
    test('an embedded value mutated in place is detected and flushed once', () async {
      final client = FakeDatabaseClient();
      final repository = SimpleJetleafRepository<TestPlace, String>(
        placeMetadata,
        client,
        const SqliteDialect(),
      );
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final place = TestPlace()
          ..id = 'place-1'
          ..name = 'HQ'
          ..location = (TestGeoPoint()
            ..latitude = '1'
            ..longitude = '2');
        context.attachLoaded(placeMetadata, place);

        expect(context.isDirty(place), isFalse);

        place.location!.latitude = '3';
        expect(context.isDirty(place), isTrue);

        await repository.flush();
        expect(updateStatements(client, 'test_places'), hasLength(1));

        await repository.flush();
        expect(updateStatements(client, 'test_places'), hasLength(1));
      });
    });
  });

  group('cascade and cycles', () {
    test('a cascaded self reference terminates', () async {
      final client = FakeDatabaseClient();
      final repository = SimpleJetleafRepository<TestNode, String>(
        nodeMetadata,
        client,
        const SqliteDialect(),
      );
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final parent = TestNode()..name = 'parent';
        final child = TestNode()..name = 'child';
        parent.children = [child];
        child.parent = parent;

        await repository.save(parent);

        expect(context.getPendingInserts(nodeMetadata), hasLength(2));

        await repository.flush();

        expect(parent.id, isNotNull);
        expect(child.id, isNotNull);
        expect(child.parent, same(parent));
      });
    });

    test('cascade remove deletes children before the parent', () async {
      final client = FakeDatabaseClient();
      final repository = SimpleJetleafRepository<TestNode, String>(
        nodeMetadata,
        client,
        const SqliteDialect(),
      );
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final parent = TestNode()..id = 'p'..name = 'parent';
        final child = TestNode()..id = 'c'..name = 'child';
        parent.children = [child];
        child.parent = parent;
        context.attachLoaded(nodeMetadata, parent);
        context.attachLoaded(nodeMetadata, child);

        await repository.delete(parent);
        await repository.flush();
      });

      final deletes = deleteStatements(client, 'test_nodes').toList();
      expect(deletes.map((statement) => statement.parameters.single), ['c', 'p']);
    });

    test('rollback clears the context and writes nothing', () async {
      final client = FakeDatabaseClient();
      final repository = libraryRepository(client);
      final context = newContext();
      final manager = DataSourceTransactionManager(_SingleConnectionFactory(client));

      await expectLater(
        DefaultUnitOfWork(context).runInTransaction(
          manager,
          (active) async {
            final library = managedLibrary(active as ConfigurablePersistenceContext, tags: ['a']);
            library.tags.add('b');
            throw StateError('boom');
          },
          () => repository.flush(),
        ),
        throwsA(isA<StateError>()),
      );

      expect(client.transactionRollbackCount, 1);
      expect(client.recorded.where((s) => s.sql.toLowerCase().contains('test_library_tags')), isEmpty);
      expect(context.getCollectionChanges(), isEmpty);
    });
  });
}

final class _SingleConnectionFactory implements ConnectionFactory {
  final FakeDatabaseClient client;

  _SingleConnectionFactory(this.client);

  @override
  Future<PooledConnection> getConnection() async => PooledConnection(client);

  @override
  Future<void> close() async {}

  @override
  int? getMaxConnections() => 2;
}
