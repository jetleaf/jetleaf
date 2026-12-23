// test/persistence/managed_collection_test.dart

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

  setUp(() {
    registry = EntityMetadataRegistry.instance;
    authorMetadata = registry.get<TestAuthor>();
    bookMetadata = registry.get<TestBook>();
  });

  ConfigurablePersistenceContext newContext() =>
      DefaultPersistenceContext(metadataRegistry: registry);

  TestAuthor managedAuthor(ConfigurablePersistenceContext context) {
    final author = TestAuthor()..id = 'author-1';
    context.attachLoaded(authorMetadata, author);
    return author;
  }

  group('collection change detection', () {
    test('reports added elements by identity', () {
      final context = newContext();
      final author = managedAuthor(context);
      final book = TestBook()..title = 'New';

      author.books.add(book);

      final changes = context.getCollectionChanges();
      expect(changes, hasLength(1));
      expect(changes.single.getOwner(), same(author));
      expect(changes.single.getRelationship().getProperty(), 'books');
      expect(changes.single.getAdded(), [same(book)]);
      expect(changes.single.getRemoved(), isEmpty);
    });

    test('reports removed elements by identity', () {
      final context = newContext();
      final author = TestAuthor()..id = 'author-1';
      final book = TestBook()..title = 'Old';
      author.books = [book];
      context.attachLoaded(authorMetadata, author);

      author.books.clear();

      final changes = context.getCollectionChanges();
      expect(changes, hasLength(1));
      expect(changes.single.getAdded(), isEmpty);
      expect(changes.single.getRemoved(), [same(book)]);
    });

    test('uses identity, not equality, when comparing elements', () {
      final context = newContext();
      final author = managedAuthor(context);
      final book = TestBook()..title = 'Same';
      author.books.add(book);
      context.processCollectionChanges();

      author.books.clear();
      author.books.add(book);

      expect(context.getCollectionChanges(), isEmpty);
    });

    test('returns nothing when the collection did not change', () {
      final context = newContext();
      managedAuthor(context);

      expect(context.getCollectionChanges(), isEmpty);
      expect(context.processCollectionChanges(), isEmpty);
    });
  });

  group('processing collection changes', () {
    test('added children are registered for persist and linked to the owner', () {
      final context = newContext();
      final author = managedAuthor(context);
      final book = TestBook()..title = 'New';
      author.books.add(book);

      context.processCollectionChanges();

      expect(book.author, same(author));
      expect(context.getState(book), EntityState.pending);
      expect(context.getPendingInserts(bookMetadata), contains(same(book)));
      expect(context.getCollectionChanges(), isEmpty,
          reason: 'the change is acknowledged in the snapshot');
    });

    test('removed children are unlinked when orphanRemoval is false', () {
      final context = newContext();
      final author = TestAuthor()..id = 'author-1';
      final book = TestBook()..editor = author;
      author.drafts = [book];
      context.attachLoaded(authorMetadata, author);

      author.drafts.clear();
      context.processCollectionChanges();

      expect(book.editor, isNull);
      expect(context.getState(book), isNot(EntityState.removed));
      expect(context.getRemovedEntities(bookMetadata), isEmpty);
    });

    test('removed children are registered for removal when orphanRemoval is true', () {
      final context = newContext();
      final author = TestAuthor()..id = 'author-1';
      final book = TestBook()..author = author;
      author.books = [book];
      context.attachLoaded(authorMetadata, author);

      author.books.clear();
      context.processCollectionChanges();

      expect(context.getState(book), EntityState.removed);
      expect(context.getRemovedEntities(bookMetadata), contains(same(book)));
    });
  });

  group('flush integration', () {
    test('flush processes managed collection changes before writing', () async {
      final client = FakeDatabaseClient();
      final repository = SimpleJetleafRepository<TestAuthor, String>(
        authorMetadata,
        client,
        const SqliteDialect(),
      );
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final author = managedAuthor(context);
        final book = TestBook()..title = 'New';
        author.books.add(book);

        await repository.flush();

        expect(book.author, same(author));
        // The added child is registered during collection processing and is
        // inserted in the same flush, so it is managed afterwards.
        expect(context.getState(book), EntityState.managed);
        expect(
          client.recorded.where((statement) => statement.sql.startsWith('INSERT')),
          hasLength(1),
        );
      });
    });

    test('a new owner is inserted before its cascaded children', () async {
      final client = FakeDatabaseClient();
      final repository = SimpleJetleafRepository<TestAuthor, String>(
        authorMetadata,
        client,
        const SqliteDialect(),
      );
      final context = newContext();

      await PersistenceContextHolder.run(context, () async {
        final author = TestAuthor()..name = 'Ada';
        final book = TestBook()..title = 'First';
        author.books.add(book);

        await repository.save(author);

        final pending = context.getPendingInserts();
        expect(pending, hasLength(2));
        expect(pending.first, same(author));
        expect(pending.last, same(book));

        await repository.flush();

        expect(author.id, isNotNull);
        expect(book.author, same(author));
      });
    });
  });
}