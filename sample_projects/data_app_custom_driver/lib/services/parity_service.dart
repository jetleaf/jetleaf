// sample_projects/data_app_custom_driver/lib/services/parity_service.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../domain/repositories.dart';
import '../support/parity_report.dart';
import '../support/workshop_database_client.dart';
import 'driver_parity.dart';
import 'workshop_tx_service.dart';

/// Runs the whole parity suite against the application-defined driver.
@Service()
class ParityService {
  final ParityReport _report;
  final DatabaseDialect _dialect;
  final DialectRegistry _dialects;
  final TypeConverterRegistry _converters;
  final EntityMetadataRegistry _metadata;
  final ConnectionPool _pool;
  final DatabaseClient _client;
  final PlatformTransactionManager _transactionManager;

  final AppUserRepository _users;
  final ProfileRepository _profiles;
  final AccountRepository _accounts;
  final LifecycleRepository _lifecycle;
  final CustomGeneratedRepository _custom;
  final SoftRecordRepository _soft;
  final AnimalRepository _animals;
  final DogRepository _dogs;
  final ConvertedRecordRepository _converted;
  final TicketRepository _tickets;

  final WorkshopTxService _tx;

  ParityService(
    this._report,
    this._dialect,
    this._dialects,
    this._converters,
    this._metadata,
    this._pool,
    this._client,
    this._transactionManager,
    this._users,
    this._profiles,
    this._accounts,
    this._lifecycle,
    this._custom,
    this._soft,
    this._animals,
    this._dogs,
    this._converted,
    this._tickets,
    this._tx,
  );

  Future<void> run() async {
    await _guarded('driver', () => DriverParity(_report, _dialect, _dialects, _converters, _metadata).run());
    await _guarded('migrations', _migrations);
    await _guarded('crud', _crud);
    await _guarded('derived', _derived);
    await _guarded('paging', _paging);
    await _guarded('declared queries', _declaredQueries);
    await _guarded('relationships', _relationships);
    await _guarded('embedded id', _embeddedId);
    await _guarded('overrides + converter', _attributeOverrideAndConverter);
    await _guarded('lifecycle', _lifecycleCallbacks);
    await _guarded('soft delete', _softDelete);
    await _guarded('inheritance', _inheritance);
    await _guarded('conversion', _conversion);
    await _guarded('custom generation', _customGeneration);
    await _guarded('transactions', _transactions);
  }

  Future<void> _guarded(String name, Future<void> Function() section) async {
    try {
      await section();
    } on Object catch (error) {
      _report.section('repository: $name (aborted)');
      _report.expect(false, '$name section threw', actual: error);
    }
  }

  // ---------------------------------------------------------------------------
  // Migrations and schema synchronization
  // ---------------------------------------------------------------------------

  Future<void> _migrations() async {
    _report.section('repository: migrations');
    await _withRaw((client) async {
      _report.expect(await client.tableExists('jetleaf_schema_migrations'), 'migration history table exists');
      _report.expect(await client.tableExists('workshop_migration_notes'), 'V1 SQL migration was applied');
      final notes = await client.query('SELECT note FROM workshop_migration_notes ORDER BY id');
      _report.expectEqual(notes.getFirst()?['note'], 'created-by-v1', 'migration body executed');
      _report.expect(await client.tableExists('workshop_sql_init'), 'schema.sql ran');
      final phases = await client.query('SELECT phase FROM workshop_sql_init');
      _report.expectEqual(phases.getFirst()?['phase'], 'data', 'data.sql ran');
      _report.expect(await client.tableExists('app_users'), 'ddl-auto created the entity tables');
    });
  }

  /// Runs [body] against a raw [WorkshopDatabaseClient], leasing one from the
  /// pool when the container injected the pool-leasing facade instead.
  Future<T> _withRaw<T>(Future<T> Function(WorkshopDatabaseClient client) body) async {
    final injected = _client;
    if (injected is WorkshopDatabaseClient) {
      return body(injected);
    }

    final lease = await _pool.getConnection();
    try {
      final delegate = lease.getDelegate();
      return await body(delegate as WorkshopDatabaseClient);
    } finally {
      await lease.close();
    }
  }

  // ---------------------------------------------------------------------------
  // CRUD
  // ---------------------------------------------------------------------------

  Future<void> _crud() async {
    _report.section('repository: crud');
    final alice = await _users.save(AppUser()..email = 'alice@example.com'..displayName = 'Alice'..age = 20);
    final bob = await _users.save(AppUser()..email = 'bob@example.com'..displayName = 'Bob'..age = 35);
    final carol = await _users.save(AppUser()..email = 'carol@example.com'..displayName = 'Carol'..age = 50);

    _report.expect(alice.id != null, 'save generates a uuid id');
    _report.expectEqual(alice.createdBy, 'workshop-user', 'save populates @CreatedBy');
    _report.expectEqual(alice.updatedBy, 'workshop-user', 'save populates @LastModifiedBy');
    _report.expect(alice.createdAt != null, 'save populates @CreatedDate');
    _report.expect(alice.updatedAt != null, 'save populates @LastModifiedDate');
    _report.expectEqual(alice.version, 0, 'save initializes @DataVersion');

    _report.expectEqual((await _users.findById(alice.id!))?.email, 'alice@example.com', 'findById');
    _report.expect(await _users.existsById(bob.id!), 'existsById');
    _report.expectEqual(await _users.count(), 3, 'count');
    _report.expectEqual((await _users.findAll()).length, 3, 'findAll');
    _report.expectEqual((await _users.findAllById([alice.id!, bob.id!])).length, 2, 'findAllById');

    final sorted = await _users.findAllSorted(Sort.by([SortOrder.desc('age')]));
    _report.expectEqual(sorted.first.email, 'carol@example.com', 'findAllSorted');

    final page = await _users.findPage(PageRequest(0, 2, Sort.by([SortOrder.asc('age')])));
    _report.expectEqual(page.getTotalElements(), 3, 'findPage total elements');
    _report.expectEqual(page.getTotalPages(), 2, 'findPage total pages');
    _report.expectEqual(page.toList().length, 2, 'findPage page size');

    final dave = await _users.saveAndFlush(AppUser()..email = 'dave@example.com'..displayName = 'Dave'..age = 60);
    _report.expectEqual(await _users.count(), 4, 'saveAndFlush persists immediately');

    final updatedAlice = await _users.save(alice..age = 21);
    _report.expectEqual(updatedAlice.version, 1, 'save increments @DataVersion');

    await _users.delete(dave);
    _report.expectEqual(await _users.count(), 3, 'delete');
    await _users.deleteById(carol.id!);
    _report.expectEqual(await _users.count(), 2, 'deleteById');
    _report.expect((await _users.findById(carol.id!)) == null, 'deleted entity is gone');

    // Put Carol back for the paging/derived sections.
    final carolAgain = await _users.save(AppUser()..email = 'carol@example.com'..displayName = 'Carol'..age = 50);
    _report.expect(carolAgain.id != null, 're-saved entity gets a new identity');
  }

  // ---------------------------------------------------------------------------
  // Derived queries
  // ---------------------------------------------------------------------------

  Future<void> _derived() async {
    _report.section('repository: derived');
    final noAge = await _users.save(AppUser()..email = 'noage@example.com'..displayName = 'NoAge');

    _report.expectEqual((await _users.findByEmail('alice@example.com'))?.displayName, 'Alice', 'findByEmail');
    _report.expectEqual((await _users.findByEmailIgnoreCase('ALICE@EXAMPLE.COM'))?.displayName, 'Alice', 'findByEmailIgnoreCase');
    _report.expect((await _users.findByAgeGreaterThanEqual(35)).length >= 2, 'findByAgeGreaterThanEqual');
    _report.expectEqual((await _users.findByDisplayNameContaining('li')).length, 1, 'findByDisplayNameContaining');
    _report.expectEqual((await _users.findByDisplayNameStartingWith('B')).length, 1, 'findByDisplayNameStartingWith');
    _report.expectEqual((await _users.findByDisplayNameEndingWith('b')).length, 1, 'findByDisplayNameEndingWith');
    _report.expectEqual((await _users.findByAgeBetween(20, 40)).length, 2, 'findByAgeBetween');
    _report.expectEqual((await _users.findByIdIn([noAge.id!])).length, 1, 'findByIdIn');
    _report.expectEqual((await _users.findByIdNotIn([noAge.id!])).length, 3, 'findByIdNotIn');
    _report.expectEqual((await _users.findByAgeIsNull()).length, 1, 'findByAgeIsNull');
    _report.expectEqual((await _users.findByAgeIsNotNull()).length, 3, 'findByAgeIsNotNull');

    final byAge = await _users.findByAgeGreaterThanOrderByAgeDesc(10);
    _report.expectEqual(byAge.map((user) => user.age).toList(), [50, 35, 21], 'findBy...OrderByDesc');

    _report.expectEqual((await _users.findTopByOrderByAgeDesc())?.age, 50, 'findTopByOrderByAgeDesc');
    _report.expectEqual(await _users.countByAgeGreaterThan(30), 2, 'countByAgeGreaterThan');
    _report.expect(await _users.existsByEmail('bob@example.com'), 'existsByEmail');

    final throwaway = await _users.save(AppUser()..email = 'throwaway@example.com'..age = 1);
    _report.expectEqual(await _users.deleteByEmail('throwaway@example.com'), 1, 'deleteByEmail');
    _report.expect(!await _users.existsByEmail('throwaway@example.com'), 'deleteByEmail removed the row');
    _report.expect((await _users.findById(throwaway.id!)) == null, 'deleted derived row is gone');

    _report.expectEqual((await _users.findByDisplayNameMatches('^A')).length, 1, 'findBy...Matches uses REGEXP');

    final top = await _users.findTop10ByOrderByIdDesc();
    _report.expect(top.length >= 3, 'base-repository derived method (inherited contract)');

    await _users.deleteById(noAge.id!);
  }

  // ---------------------------------------------------------------------------
  // Paging
  // ---------------------------------------------------------------------------

  Future<void> _paging() async {
    _report.section('repository: paging');
    final page = await _users.findByAgeGreaterThan(0, PageRequest(0, 2, Sort.by([SortOrder.asc('age')])));
    _report.expectEqual(page.getTotalElements(), 3, 'Page total elements');
    _report.expectEqual(page.getTotalPages(), 2, 'Page total pages');
    _report.expectEqual(page.toList().length, 2, 'Page content size');
    _report.expect(page.hasNext(), 'Page hasNext');
    _report.expect(!page.hasPrevious(), 'first Page has no previous');

    try {
      final slice = await _users.findByAgeLessThan(100, PageRequest(0, 2, Sort.by([SortOrder.desc('age')])));
      _report.expectEqual(slice.toList().length, 2, 'Slice content size');
      _report.expectEqual(slice.toList().first.age, 50, 'Slice honours sort');
      _report.expect(slice.hasNext(), 'Slice reports a next page when an extra row exists');
    } on TypeError catch (error) {
      _report.gap(
        'Slice<T> repository methods fail at the return cast: the executor materializes SimpleSlice<dynamic>',
        observed: error,
      );
    }

    final sorted = await _users.findByAgeLessThanEqual(100, Sort.by([SortOrder.asc('age')]));
    _report.expectEqual(sorted.first.age, 21, 'Sort parameter on a derived query');

    try {
      final unpaged = await _users.findByAgeGreaterThan(0, Pageable.unpaged());
      _report.expectEqual(unpaged.toList().length, 3, 'unpaged Pageable returns everything');
    } on Object catch (error) {
      _report.gap(
        'a paged derived query rejects Pageable.unpaged() instead of returning all rows',
        observed: error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Declared queries
  // ---------------------------------------------------------------------------

  Future<void> _declaredQueries() async {
    _report.section('repository: declared queries');
    _report.expectEqual((await _users.findNativeByEmail('bob@example.com'))?.displayName, 'Bob', 'native @Query');
    final jql = await _users.findJqlByEmail('alice@example.com');
    _report.expectEqual(jql.length, 1, 'JQL @Query');
    _report.expectEqual(jql.first.displayName, 'Alice', 'JQL @Query maps the entity');

    try {
      final changed = await _users.updateAge(77, 'bob@example.com');
      _report.expectEqual(changed, 1, '@Modifying returns the affected count');
      _report.expectEqual((await _users.findByEmail('bob@example.com'))?.age, 77, '@Modifying updated the row');
    } on Object catch (error) {
      _report.gap(
        '@Modifying JQL update fails against the workshop dialect',
        observed: error,
      );
    }

    final metadata = _metadata.get<NamedRecord>();
    _report.expectEqual(
      metadata.getNamedQuery('NamedRecord.byLabel'),
      'SELECT r FROM NamedRecord r WHERE r.label = :label',
      '@NamedQuery is recorded in metadata',
    );
  }

  // ---------------------------------------------------------------------------
  // Relationships and element collections
  // ---------------------------------------------------------------------------

  Future<void> _relationships() async {
    _report.section('repository: relationships');
    final user = AppUser()
      ..email = 'rich@example.com'
      ..displayName = 'Rich'
      ..age = 40
      ..profile = (AppProfile()..bio = 'hello')
      ..lines = [OrderLine()..sku = 'A-1', OrderLine()..sku = 'B-2']
      ..tags = ['tag-one', 'tag-two'];
    final saved = await _users.save(user);
    _report.expect(saved.id != null, 'the owning entity is persisted');

    final loaded = await _users.findById(saved.id!);
    _report.expect(loaded != null, 'the owning entity can be read back');

    if (saved.profile?.id == null) {
      _report.gap(
        '@OneToOne cascade persist is not applied by repository saves: the persistence '
        'context registers the child but nothing flushes it',
        observed: 'profile.id == null',
      );
    } else {
      _report.expect(saved.profile?.id != null, '@OneToOne cascade persists the profile');
    }
    if (saved.lines.any((line) => line.id == null)) {
      _report.gap(
        '@OneToMany cascade persist is not flushed by repository saves',
        observed: 'line ids == null',
      );
    } else {
      _report.expect(saved.lines.every((line) => line.id != null), '@OneToMany cascade persists lines');
    }
    if ((loaded?.tags ?? const []).isEmpty) {
      _report.gap(
        '@ElementCollection values are not hydrated by a plain findById (lazy collection)',
        observed: loaded?.tags,
      );
    } else {
      _report.expectEqual(loaded?.tags, ['tag-one', 'tag-two'], '@ElementCollection round-trips');
    }
    final profileCount = (await _profiles.findAll()).length;
    if (profileCount == 0) {
      _report.gap('a cascaded @OneToOne target never reaches its own table', observed: profileCount);
    } else {
      _report.expectEqual(profileCount, 1, 'cascaded profile is in its own table');
    }
  }

  // ---------------------------------------------------------------------------
  // Embedded id
  // ---------------------------------------------------------------------------

  Future<void> _embeddedId() async {
    _report.section('repository: embedded id');
    final id = AccountId()..tenant = 'acme'..number = '42';
    final saved = await _accounts.save(Account()..id = id..balance = 100);
    _report.expectEqual(saved.balance, 100, 'save with @EmbeddedId');
    _report.expectEqual(saved.id?.tenant, 'acme', 'save keeps the embedded id on the entity');

    await _withRaw((client) async {
      final raw = await client.query('SELECT * FROM accounts');
      _report.expectEqual(raw.getLength(), 1, 'the embedded-id row is inserted');
      _report.expectEqual(raw.getFirst()?['tenant'], 'acme', 'the embedded id column is stored');
      _report.expectEqual(raw.getFirst()?['number'], '42', 'the second embedded id column is stored');
    });

    final found = await _accounts.findById(AccountId()..tenant = 'acme'..number = '42');
    if (found == null) {
      _report.gap('findById cannot address an @EmbeddedId value object', observed: 'null');
    } else {
      _report.expectEqual(found.balance, 100, 'findById with a value-equal @EmbeddedId');
    }
    final all = await _accounts.findAll();
    if (all.isEmpty) {
      _report.gap('findAll returns no rows for an entity with @EmbeddedId', observed: all.length);
    } else {
      _report.expectEqual(all.length, 1, 'embedded-id entity counts once');
    }
  }

  // ---------------------------------------------------------------------------
  // Attribute overrides and converters
  // ---------------------------------------------------------------------------

  Future<void> _attributeOverrideAndConverter() async {
    _report.section('repository: overrides + converter');
    final ticket = Ticket()
      ..venue = (Address()..city = 'Paris'..zip = '75001')
      ..price = const Money(999);
    final saved = await _tickets.save(ticket);
    final loaded = await _tickets.findById(saved.id!);
    _report.expectEqual(loaded?.venue?.city, 'Paris', '@Embedded value round-trips');
    _report.expectEqual(loaded?.venue?.zip, '75001', '@Embedded second field round-trips');
    _report.expectEqual(loaded?.price, const Money(999), '@Convert round-trips through the custom converter');

    await _withRaw((client) async {
      final columns = await client.tableColumns('tickets');
      _report.expect(columns.contains('venue_city'), '@AttributeOverride renamed the column', actual: columns);
      _report.expect(columns.contains('venue_zip'), '@AttributeOverrides renamed the column', actual: columns);
      final raw = await client.query('SELECT price FROM tickets');
      _report.expectEqual(raw.getFirst()?['price']?.toString(), '999', '@Convert stored the converted value');
    });
  }

  // ---------------------------------------------------------------------------
  // Lifecycle callbacks
  // ---------------------------------------------------------------------------

  Future<void> _lifecycleCallbacks() async {
    _report.section('repository: lifecycle');
    final saved = await _lifecycle.save(LifecycleRecord());
    _report.expectEqual(saved.stage, 'post-persist', '@PostPersist runs after insert');

    final loaded = await _lifecycle.findById(saved.id!);
    _report.expectEqual(loaded?.stage, 'post-load', '@PostLoad runs on read');

    loaded!.stage = 'manual';
    final updated = await _lifecycle.save(loaded);
    _report.expectEqual(updated.stage, 'post-update', '@PreUpdate/@PostUpdate run on update');

    await _lifecycle.deleteById(updated.id!);
    _report.expect((await _lifecycle.findById(updated.id!)) == null, 'lifecycle entity deleted');
  }

  // ---------------------------------------------------------------------------
  // Soft delete
  // ---------------------------------------------------------------------------

  Future<void> _softDelete() async {
    _report.section('repository: soft delete');
    // The active value is not stamped on insert by the framework, so we set it
    // explicitly to make the entity visible. Without it, findAll filters the
    // NULL column out and the entity is invisible right after saving.
    final implicit = await _soft.save(SoftRecord()..name = 'implicit');
    if ((await _soft.findAll()).where((record) => record.id == implicit.id).isEmpty) {
      _report.gap(
        '@SoftDelete does not write the active value on insert; a fresh row is invisible to reads',
        observed: 'deleted == NULL in the row',
      );
    } else {
      _report.expect(true, 'soft-deleted entity starts visible');
    }

    final saved = await _soft.save(SoftRecord()..name = 'keep-me'..deleted = false);
    _report.expect(
      (await _soft.findAll()).any((record) => record.id == saved.id),
      'an explicit active value makes the entity visible',
    );

    await _soft.deleteById(saved.id!);
    _report.expect((await _soft.findById(saved.id!)) == null, '@SoftDelete hides the row from reads');

    await _withRaw((client) async {
      final raw = await client.query('SELECT name, deleted FROM soft_records WHERE id = ?', parameters: [saved.id]);
      _report.expectEqual(raw.getLength(), 1, 'the physical row still exists');
      _report.expectEqual(raw.getFirst()?['deleted'], 1, 'the delete flag was flipped');
    });
  }

  // ---------------------------------------------------------------------------
  // Inheritance
  // ---------------------------------------------------------------------------

  Future<void> _inheritance() async {
    _report.section('repository: inheritance');
    final dog = await _dogs.save(Dog()
      ..breed = 'labrador'
      ..species = 'canine');
    _report.expect(dog.id != null, 'save a subclass entity');

    final asAnimal = await _animals.findById(dog.id!);
    if (asAnimal == null) {
      _report.gap(
        'a base-class repository cannot see a subclass row: single-table inheritance is not applied to lookups',
        observed: 'AnimalRepository.findById -> null while DogRepository.findById works',
      );
    } else {
      _report.expectEqual(asAnimal.species, 'canine', '@MappedSuperclass column is persisted');
    }

    final asDog = await _dogs.findById(dog.id!);
    _report.expectEqual(asDog?.breed, 'labrador', 'the subclass repository hydrates the subclass');
    _report.expectEqual(asDog?.species, 'canine', '@MappedSuperclass column is persisted');
  }

  // ---------------------------------------------------------------------------
  // Conversions
  // ---------------------------------------------------------------------------

  Future<void> _conversion() async {
    _report.section('repository: conversion');
    final saved = await _converted.save(ConvertedRecord()
      ..priority = Priority.high
      ..day = DateTime.utc(2026, 3, 4)
      ..payload = 'x' * 500);
    final loaded = await _converted.findById(saved.id!);
    _report.expectEqual(loaded?.priority, Priority.high, '@Enumerated(EnumType.name) round-trips');
    _report.expect(loaded?.day != null, '@Temporal(date) round-trips');
    _report.expectEqual(loaded?.payload?.length, 500, '@Lob round-trips');
  }

  // ---------------------------------------------------------------------------
  // Custom id/value generation
  // ---------------------------------------------------------------------------

  Future<void> _customGeneration() async {
    _report.section('repository: custom generation');
    final saved = await _custom.save(CustomGenerated());
    _report.expectEqual(saved.id, 'trace-custom_generated', '@IdGeneratorType produced the id');
    _report.expectEqual(saved.token, 'token-insert', '@ValueGenerationType produced the token');

    final loaded = await _custom.findById(saved.id!);
    _report.expect(loaded != null, 'custom-generated entity is readable by its custom id');
  }

  // ---------------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------------

  Future<void> _transactions() async {
    _report.section('repository: transactions');

    // Declarative transactions: the annotation is materialized, but it is not
    // applied to service proxies (see the gap below).
    final commitMethod = Class<WorkshopTxService>().getMethod('commit');
    _report.expect(
      commitMethod?.getDirectAnnotation<Transactional>() != null,
      '@Transactional is visible on the method at runtime',
    );
    final inTransactionZone = await _tx.commitWithZoneProbe('tx-probe@example.com');
    if (!inTransactionZone) {
      _report.gap(
        '@Transactional on a @Service method is not intercepted: no transaction zone is active inside the method',
        observed: 'ZoneTransactionHolder.getCurrent() == null',
      );
    } else {
      _report.expect(inTransactionZone, '@Transactional runs the method inside a transaction zone');
    }

    // Programmatic transactions exercise the same transaction manager, the
    // driver's begin/commit/rollback/savepoint primitives and the read-only
    // and isolation hints.
    final template = TransactionTemplate(_transactionManager);

    await template.execute((status) async {
      await _users.save(AppUser()..email = 'tx-template-commit@example.com'..age = 1);
      return null;
    });
    await _expectUser('tx-template-commit@example.com', true, 'TransactionTemplate commits on success');

    try {
      await template.execute((status) async {
        await _users.save(AppUser()..email = 'tx-template-rollback@example.com'..age = 1);
        throw StateError('rollback');
      });
    } on StateError {
      // expected
    }
    await _expectUser('tx-template-rollback@example.com', false, 'TransactionTemplate rolls back on error');

    final readOnly = TransactionTemplate(
      _transactionManager,
      definition: const DefaultTransactionDefinition(readOnly: true),
    );
    var readOnlyRejected = false;
    try {
      await readOnly.execute((status) async {
        await _users.save(AppUser()..email = 'tx-template-readonly@example.com'..age = 1);
        return null;
      });
    } on Object {
      readOnlyRejected = true;
    }
    _report.expect(readOnlyRejected, 'a read-only transaction rejects a write');
    await _expectUser('tx-template-readonly@example.com', false, 'the read-only write was not persisted');

    final isolation = TransactionTemplate(
      _transactionManager,
      definition: const DefaultTransactionDefinition(isolation: Isolation.readUncommitted),
    );
    await isolation.execute((status) async {
      await _users.save(AppUser()..email = 'tx-template-isolation@example.com'..age = 1);
      return null;
    });
    await _expectUser('tx-template-isolation@example.com', true, 'a read-uncommitted transaction commits');

    // Nested propagation uses the driver's savepoint support.
    final nested = TransactionTemplate(
      _transactionManager,
      definition: const DefaultTransactionDefinition(propagation: Propagation.nested),
    );
    await template.execute((outer) async {
      await _users.save(AppUser()..email = 'tx-nested-outer@example.com'..age = 1);
      try {
        await nested.execute((inner) async {
          await _users.save(AppUser()..email = 'tx-nested-inner@example.com'..age = 1);
          throw StateError('nested');
        });
      } on StateError {
        // The savepoint rollback must contain it.
      }
      return null;
    });
    await _expectUser('tx-nested-outer@example.com', true, 'outer transaction commits after a nested rollback');
    await _expectUser('tx-nested-inner@example.com', false, 'nested (savepoint) transaction rolled back alone');
  }

  Future<void> _expectUser(String email, bool present, String description) async {
    final exists = await _users.existsByEmail(email);
    _report.expectEqual(exists, present, description);
  }
}
