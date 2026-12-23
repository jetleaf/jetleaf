// sample_projects/data_app_mongo/lib/parity/parity_suite.dart

import 'dart:async';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

import '../data_config.dart';
import '../domain/entities.dart';
import '../domain/repositories.dart';
import '../services/catalog_service.dart';
import '../support/parity_report.dart';
import '../support/recording_aggregation_executor.dart';
import '../support/recording_document_client.dart';

/// Runs every parity check and prints the summary.
///
/// The checks are grouped by jetleaf_data annotation family. Repository flows
/// run against the container-provided repositories; the MongoDB dialect,
/// criteria/update/aggregation builders, index specification and template are
/// exercised directly; cache, tenancy and migration-history decorators run on
/// isolated recording clients so they cannot disturb the main store.
@Service()
class ParitySuite {
  /// Exit code of the last run; main.dart reads it after the container closes.
  static int exitCode = 0;

  final AppUserRepository _users;
  final ProfileRepository _profiles;
  final AccountRepository _accounts;
  final LifecycleRepository _lifecycles;
  final CustomGeneratedRepository _custom;
  final SoftRecordRepository _soft;
  final AnimalRepository _animals;
  final DogRepository _dogs;
  final OrderLineRepository _orders;
  final ConvertedRecordRepository _converted;
  final NamedRecordRepository _named;
  final MongoSessionRepository _sessions;
  final CatalogService _catalog;
  final DatabaseDialect _dialect;

  ParitySuite(
    this._users,
    this._profiles,
    this._accounts,
    this._lifecycles,
    this._custom,
    this._soft,
    this._animals,
    this._dogs,
    this._orders,
    this._converted,
    this._named,
    this._sessions,
    this._catalog,
    this._dialect,
  );

  RecordingDocumentClient get _client => DataConfig.client;

  /// Operations recorded before the suite reset the client (startup work such
  /// as the migration history read).
  late List<RecordedOperation> _startupOperations;

  /// Number of recorded operations; used to scope assertions to one call.
  int _mark() => _client.recorder.operations.length;

  List<RecordedOperation> _since(int mark) =>
      _client.recorder.operations.skip(mark).toList();

  RecordedOperation? _lastOf(int mark, String kind) {
    final operations = _since(mark).where((operation) => operation.kind == kind).toList();
    return operations.isEmpty ? null : operations.last;
  }

  AppUser _user(String email, {String? name, int? age}) => AppUser()
    ..email = email
    ..displayName = name
    ..age = age;

  Future<void> run() async {
    final report = ParityReport();
    // Keep the startup operations (migration history read) before resetting.
    _startupOperations = List.of(_client.recorder.operations);
    _client.reset();

    await _contextSection(report);
    await _annotationSection(report);
    await _partTreeSection(report);
    await _exampleSection(report);
    await _entitySection(report);
    await _derivedQuerySection(report);
    await _pagingSection(report);
    await _declaredQuerySection(report);
    await _namedQuerySection(report);
    await _lifecycleSection(report);
    await _softDeleteSection(report);
    await _inheritanceSection(report);
    await _conversionSection(report);
    await _generationSection(report);
    await _embeddedAndRelationshipSection(report);
    await _mongoSessionSection(report);
    await _mongoDialectSection(report);
    await _mongoCriteriaSection(report);
    await _mongoUpdateSection(report);
    await _mongoAggregationSection(report);
    await _mongoIndexSection(report);
    await _mongoAnnotationSection(report);
    await _mongoTemplateSection(report);
    await _cacheSection(report);
    await _tenancySection(report);
    await _persistenceSection(report);
    await _transactionSection(report);
    await _callbackSection(report);
    await _domainEventSection(report);
    await _configurationSection(report);
    await _migrationSection(report);
    await _clientContractSection(report);

    report.printSummary();
    exitCode = report.exitCode;
  }

  // ===========================================================================
  // Context / configuration
  // ===========================================================================

  Future<void> _contextSection(ParityReport report) async {
    report.section('context');

    await report.check('container provides the MongoDialect', () async {
      expectTrue(_dialect is MongoDialect, 'expected MongoDialect, got ${_dialect.runtimeType}');
      expectTrue(!_dialect.isRelational(), 'document dialect must not be relational');
    });

    await report.check('container provides a document-capable client', () async {
      expectTrue(_client.supportsDocuments(), 'supportsDocuments:');
      expectTrue(!_client.supportsSql(), 'supportsSql must be false for the document driver');
      expectTrue(await _client.isValid(), 'isValid:');
    });
  }

  // ===========================================================================
  // Entity mapping / persistence
  // ===========================================================================

  Future<void> _entitySection(ParityReport report) async {
    report.section('entity-mapping');

    await report.check('save inserts a document into the collection', () async {
      final user = _user('ada@example.com', name: 'Ada Lovelace', age: 36)
        ..address = (Address()
          ..city = 'Berlin'
          ..zip = '10115');
      final mark = _mark();
      final saved = await _users.save(user);
      expectNotNull(saved.id, 'generated id:');
      expectEquals(saved.version, 0, 'initial version:');
      expectNotNull(saved.createdAt, 'createdAt:');
      expectNotNull(saved.updatedAt, 'updatedAt:');
      expectEquals(saved.createdBy, 'container', 'createdBy:');
      expectEquals(saved.updatedBy, 'container', 'updatedBy:');
      final insert = _lastOf(mark, 'insert');
      expectNotNull(insert, 'insert operation:');
      expectEquals(insert!.collection, 'app_users', 'collection:');
      expectTrue(insert.document!.containsKey('_id'), 'inserted document should carry the _id column');
      expectTrue(insert.document!.containsKey('city'), 'embedded Address should flatten into columns');
    });

    await report.check('findById reads the saved document back', () async {
      final all = await _users.findAll();
      expectTrue(all.isNotEmpty, 'expected at least one saved user');
      final found = await _users.findById(all.first.id!);
      expectNotNull(found, 'findById:');
      expectEquals(found!.email, all.first.email, 'email:');
    });

    await report.check('embedded value round-trips', () async {
      final found = await _users.findByEmail('ada@example.com');
      expectNotNull(found, 'findByEmail:');
      expectEquals(found!.address?.city, 'Berlin', 'address.city:');
      expectEquals(found.address?.zip, '10115', 'address.zip:');
    });

    await report.check('update writes a \$set with id+version filter', () async {
      final user = expectNotNull(await _users.findByEmail('ada@example.com'));
      user.displayName = 'Ada Updated';
      final mark = _mark();
      final saved = await _users.save(user);
      expectEquals(saved.version, 1, 'incremented version:');

      final update = _lastOf(mark, 'update');
      expectNotNull(update, 'update operation:');
      expectDeepEquals(update!.filter, {
        '_id': user.id,
        'version': 0,
      }, 'update filter:');
      expectTrue(update.document!.containsKey(r'$set'), 'update must be an operator document');
      expectEquals((update.document![r'$set'] as Map)['display_name'], 'Ada Updated', r'$set.display_name:');
    });

    await report.check('optimistic lock fails when the version is stale', () async {
      final first = expectNotNull(await _users.findById((await _users.findAll()).first.id!));
      final staleCopy = expectNotNull(await _users.findById(first.id!));
      await _users.save(first);
      staleCopy.version = 0;
      staleCopy.displayName = 'stale';
      await expectThrows<OptimisticLockException>(() => _users.save(staleCopy), 'stale update:');
    });

    await report.check('deleteById removes the document', () async {
      final user = await _users.save(_user('delete-me@example.com'));
      await _users.deleteById(user.id!);
      expectNull(await _users.findById(user.id!), 'after delete:');
    });

    await report.check('count uses countDocuments', () async {
      final mark = _mark();
      final total = await _users.count();
      expectTrue(total >= 1, 'count should be at least 1, got $total');
      expectNotNull(_lastOf(mark, 'count'), 'count operation:');
    });

    await report.check('existsById uses a limited document lookup', () async {
      final user = expectNotNull(await _users.findByEmail('ada@example.com'));
      expectTrue(await _users.existsById(user.id!), 'existsById:');
      expectTrue(!await _users.existsById('missing-id'), 'existsById(missing):');
    });
  }

  // ===========================================================================
  // Derived queries
  // ===========================================================================

  Future<void> _derivedQuerySection(ParityReport report) async {
    report.section('derived-queries');

    await _users.save(_user('grace@example.com', name: 'Grace Hopper', age: 45));
    await _users.save(_user('alan@example.com', name: 'Alan Turing', age: 41));
    await _users.save(_user('bob@example.com', name: 'Bob Stone', age: 20));

    Future<void> expectFilter(String label, Future<void> Function() call, Map<String, Object?> filter, {Map<String, Object?>? sort}) async {
      final mark = _mark();
      await call();
      final find = _lastOf(mark, 'find');
      expectNotNull(find, '$label: find operation');
      expectDeepEquals(find!.filter, filter, '$label filter:');
      if (sort != null) expectDeepEquals(find.sort, sort, '$label sort:');
    }

    await report.check('findByEmail renders equality', () async {
      await expectFilter('findByEmail', () => _users.findByEmail('grace@example.com'), {
        'email_address': 'grace@example.com',
      });
    });

    await report.check('findByEmailIgnoreCase renders an anchored regex', () async {
      await expectFilter('findByEmailIgnoreCase', () => _users.findByEmailIgnoreCase('GRACE@example.com'), {
        'email_address': {r'$regex': '^GRACE@example\\.com\$', r'$options': 'i'},
      });
    });

    await report.check('findByAgeGreaterThanEqual renders \$gte', () async {
      await expectFilter('findByAgeGreaterThanEqual', () => _users.findByAgeGreaterThanEqual(40), {
        'age': {r'$gte': 40},
      });
    });

    await report.check('findByDisplayNameContaining expands wildcards to a regex', () async {
      await expectFilter('findByDisplayNameContaining', () => _users.findByDisplayNameContaining('Ada'), {
        'display_name': {r'$regex': '.*Ada.*'},
      });
    });

    await report.check('findByDisplayNameContainingIgnoreCase adds \$options', () async {
      await expectFilter(
        'findByDisplayNameContainingIgnoreCase',
        () => _users.findByDisplayNameContainingIgnoreCase('ada'),
        {
          'display_name': {r'$regex': '.*ada.*', r'$options': 'i'},
        },
      );
    });

    await report.check('findByDisplayNameStartingWith anchors the prefix', () async {
      await expectFilter('findByDisplayNameStartingWith', () => _users.findByDisplayNameStartingWith('Gra'), {
        'display_name': {r'$regex': '^Gra.*'},
      });
    });

    await report.check('findByDisplayNameEndingWith anchors the suffix', () async {
      await expectFilter('findByDisplayNameEndingWith', () => _users.findByDisplayNameEndingWith('per'), {
        'display_name': {r'$regex': '.*per\$'},
      });
    });

    await report.check('findByDisplayNameLike expands % to .*', () async {
      await expectFilter('findByDisplayNameLike', () => _users.findByDisplayNameLike('Ada%'), {
        'display_name': {r'$regex': '^Ada.*\$'},
      });
    });

    await report.check('findByDisplayNameNotLike wraps the regex in \$not', () async {
      await expectFilter('findByDisplayNameNotLike', () => _users.findByDisplayNameNotLike('Ada%'), {
        'display_name': {
          r'$not': {r'$regex': '^Ada.*\$'},
        },
      });
    });

    await report.check('findByAgeBetween renders \$gte/\$lte', () async {
      await expectFilter('findByAgeBetween', () => _users.findByAgeBetween(20, 40), {
        'age': {r'$gte': 20, r'$lte': 40},
      });
    });

    await report.check('findByIdIn renders \$in', () async {
      await expectFilter('findByIdIn', () => _users.findByIdIn(['a', 'b']), {
        '_id': {r'$in': ['a', 'b']},
      });
    });

    await report.check('findByIdNotIn renders \$nin', () async {
      await expectFilter('findByIdNotIn', () => _users.findByIdNotIn(['a']), {
        '_id': {r'$nin': ['a']},
      });
    });

    await report.check('findByAgeIsNull renders a null equality', () async {
      await expectFilter('findByAgeIsNull', () => _users.findByAgeIsNull(), {'age': null});
    });

    await report.check('findByAgeIsNotNull renders \$ne: null', () async {
      await expectFilter('findByAgeIsNotNull', () => _users.findByAgeIsNotNull(), {
        'age': {r'$ne': null},
      });
    });

    await report.check('findByAgeGreaterThanOrderByAgeDesc renders filter and sort', () async {
      await expectFilter(
        'findByAgeGreaterThanOrderByAgeDesc',
        () => _users.findByAgeGreaterThanOrderByAgeDesc(20),
        {
          'age': {r'$gt': 20},
        },
        sort: {'age': -1},
      );
    });

    await report.check('findTopByOrderByAgeDesc returns the oldest user', () async {
      final oldest = await _users.findTopByOrderByAgeDesc();
      expectNotNull(oldest, 'oldest:');
      expectEquals(oldest!.age, 45, 'oldest age:');
    });

    await report.check('countByAgeGreaterThan returns a number', () async {
      final count = await _users.countByAgeGreaterThan(30);
      expectTrue(count >= 2, 'expected at least two users over 30, got $count');
    });

    await report.check('existsByEmail renders an exists query', () async {
      expectTrue(await _users.existsByEmail('grace@example.com'), 'existsByEmail:');
      expectTrue(!await _users.existsByEmail('nobody@example.com'), 'existsByEmail(missing):');
    });

    await report.check('findByAgeLessThanEqual with an explicit Sort', () async {
      final mark = _mark();
      final rows = await _users.findByAgeLessThanEqual(100, Sort.by([SortOrder.asc('age')]));
      expectTrue(rows.isNotEmpty, 'expected rows');
      expectDeepEquals(_lastOf(mark, 'find')!.sort, {'age': 1}, 'sort:');
    });

    await report.check('findTop10ByOrderByIdDesc comes from the base interface', () async {
      final mark = _mark();
      final rows = await _users.findTop10ByOrderByIdDesc();
      expectTrue(rows.isNotEmpty, 'expected rows');
      expectDeepEquals(_lastOf(mark, 'find')!.sort, {'_id': -1}, 'sort:');
    });

    await report.check('deleteByEmail removes matching documents', () async {
      final affected = await _users.deleteByEmail('bob@example.com');
      expectTrue(affected >= 1, 'expected at least one deleted document, got $affected');
      expectNull(await _users.findByEmail('bob@example.com'), 'after delete:');
    });
  }

  // ===========================================================================
  // Paging
  // ===========================================================================

  Future<void> _pagingSection(ParityReport report) async {
    report.section('paging');

    await report.check('Page carries content, total and page metadata', () async {
      final page = await _users.findByAgeGreaterThan(
        0,
        PageRequest(0, 2, Sort.by([SortOrder.desc('age')])),
      );
      expectEquals(page.getSize(), 2, 'page size:');
      expectEquals(page.getNumber(), 0, 'page number:');
      expectTrue(page.getContent().length <= 2, 'content length:');
      expectTrue(page.getTotalElements() >= 3, 'total elements:');
      expectTrue(page.getTotalPages() >= 2, 'total pages:');
      expectTrue(page.hasNext(), 'hasNext:');
    });

    await report.check('Page second page applies skip', () async {
      final mark = _mark();
      final page = await _users.findByAgeGreaterThan(0, PageRequest(1, 2));
      expectEquals(page.getNumber(), 1, 'page number:');
      final find = _lastOf(mark, 'find');
      expectEquals(find!.skip, 2, 'skip:');
      expectEquals(find.limit, 2, 'limit:');
    });

    await report.check('Slice returns the requested chunk', () async {
      final slice = await _users.findByAgeLessThan(100, PageRequest(0, 1));
      expectEquals(slice.getContent().length, 1, 'slice content:');
      expectEquals(slice.getSize(), 1, 'slice size:');
      expectTrue(slice.hasNext(), 'slice hasNext:');
    });
  }

  // ===========================================================================
  // Declared queries (document dialect limitation)
  // ===========================================================================

  Future<void> _declaredQuerySection(ParityReport report) async {
    report.section('declared-queries');

    await report.check('@Query JQL runs on a document store', () async {
      final rows = await _users.findJqlByEmail('ada@example.com');
      expectTrue(rows.isNotEmpty, 'unexpected empty JQL result');
    });

    await report.check('@Query native JSON runs on a document store', () async {
      final user = await _users.findNativeByEmail('ada@example.com');
      expectNotNull(user, 'native query user');
    });

    await report.check('@Modifying JQL updates documents', () async {
      final affected = await _users.updateAge(50, 'ada@example.com');
      expectEquals(affected, 1, 'affected:');
      final updated = await _users.findByEmail('ada@example.com');
      expectEquals(updated?.age, 50, 'updated age:');
    });

    _client.recorder.clearViolations();
  }

  // ===========================================================================
  // Named queries
  // ===========================================================================

  Future<void> _namedQuerySection(ParityReport report) async {
    report.section('named-queries');

    await report.check('@NamedQuery is stored on the entity metadata', () async {
      final metadata = EntityMetadataRegistry.instance.get<NamedRecord>();
      expectEquals(
        metadata.getNamedQuery('NamedRecord.byLabel'),
        'SELECT r FROM NamedRecord r WHERE r.label = :label',
        'named query:',
      );
    });

    await report.check('derived query on the named entity still runs', () async {
      await _named.save(NamedRecord()..label = 'alpha');
      final rows = await _named.findByLabel('alpha');
      expectEquals(rows.length, 1, 'rows:');
    });

    await report.check('named query executes by convention', () async {
      await _named.save(NamedRecord()..label = 'beta');
      final rows = await _named.byLabel('beta');
      expectEquals(rows.length, 1, 'rows:');
      expectEquals(rows.single.label, 'beta', 'label:');
    });
  }

  // ===========================================================================
  // Lifecycle
  // ===========================================================================

  Future<void> _lifecycleSection(ParityReport report) async {
    report.section('lifecycle');

    await report.check('@PrePersist and @PostPersist run on insert', () async {
      final saved = await _lifecycles.save(LifecycleRecord());
      expectTrue(saved.history.contains('pre-persist'), 'pre-persist: ${saved.history}');
      expectTrue(saved.history.contains('post-persist'), 'post-persist: ${saved.history}');
      expectEquals(saved.stage, 'post-persist', 'stage:');
    });

    await report.check('@PreUpdate and @PostUpdate run on update', () async {
      final saved = await _lifecycles.findAll();
      final record = saved.first;
      record.stage = 'manual';
      final updated = await _lifecycles.save(record);
      expectTrue(updated.history.contains('pre-update'), 'pre-update: ${updated.history}');
      expectTrue(updated.history.contains('post-update'), 'post-update: ${updated.history}');
    });

    await report.check('@PostLoad runs on read', () async {
      final record = (await _lifecycles.findAll()).first;
      final loaded = await _lifecycles.findById(record.id!);
      expectNotNull(loaded, 'loaded:');
      expectEquals(loaded!.stage, 'post-load', 'stage after load:');
    });

    await report.check('@PreRemove and @PostRemove run on delete', () async {
      final record = (await _lifecycles.findAll()).first;
      await _lifecycles.delete(record);
      expectTrue(record.history.contains('pre-remove'), 'pre-remove: ${record.history}');
      expectTrue(record.history.contains('post-remove'), 'post-remove: ${record.history}');
    });
  }

  // ===========================================================================
  // Soft delete
  // ===========================================================================

  Future<void> _softDeleteSection(ParityReport report) async {
    report.section('soft-delete');

    await report.check('deleteById flips the soft-delete column instead of removing', () async {
      final saved = await _soft.save(SoftRecord()..name = 'keep-me');
      await _soft.deleteById(saved.id!);

      final stored = _client.collections['soft_records']!.where((document) => document['_id'] == saved.id);
      expectTrue(stored.isNotEmpty, 'document must still be stored');
      expectTrue(stored.first['deleted'] == true || stored.first['deleted'] == 1,
          'deleted flag: ${stored.first['deleted']}');
    });

    await report.check('findAll filters soft-deleted documents out', () async {
      final rows = await _soft.findAll();
      expectTrue(rows.every((record) => record.deleted != true), 'soft-deleted rows leaked: $rows');
    });

    await report.check('soft-delete predicate is merged into document filters', () async {
      final mark = _mark();
      await _soft.findAll();
      expectDeepEquals(_lastOf(mark, 'find')!.filter, {'deleted': 0}, 'filter:');
    });
  }

  // ===========================================================================
  // Inheritance
  // ===========================================================================

  Future<void> _inheritanceSection(ParityReport report) async {
    report.section('inheritance');

    await report.check('@MappedSuperclass columns are inherited', () async {
      final metadata = EntityMetadataRegistry.instance.get<Dog>();
      final names = metadata.getColumns().map((column) => column.getName()).toSet();
      expectTrue(names.contains('species'), 'species column missing: $names');
      expectTrue(names.contains('breed'), 'breed column missing: $names');
    });

    await report.check('@Inheritance entity persists and reads back', () async {
      final dog = await _dogs.save(Dog()
        ..species = 'canine'
        ..breed = 'labrador');
      expectNotNull(dog.id, 'dog id:');
      final found = await _dogs.findById(dog.id!);
      expectNotNull(found, 'found dog:');
      expectEquals(found!.breed, 'labrador', 'breed:');
      expectEquals(found.species, 'canine', 'species:');
    });

    await report.check('Animal metadata uses its own collection', () async {
      await _animals.count();
      final metadata = EntityMetadataRegistry.instance.get<Animal>();
      expectEquals(metadata.getTableName(), 'animals', 'collection:');
      expectTrue(metadata.getColumns().any((column) => column.getName() == 'species'), 'species column:');
    });
  }

  // ===========================================================================
  // Conversion
  // ===========================================================================

  Future<void> _conversionSection(ParityReport report) async {
    report.section('conversion');

    await report.check('enum, temporal, lob and @Convert round-trip', () async {
      final saved = await _converted.save(ConvertedRecord()
        ..priority = Priority.high
        ..day = DateTime.utc(2024, 5, 6)
        ..payload = 'long payload'
        ..shout = 'quiet');
      final found = await _converted.findById(saved.id!);
      expectNotNull(found, 'found:');
      expectEquals(found!.priority, Priority.high, 'enum:');
      expectEquals(found.shout, 'quiet', '@Convert fromColumn:');
      expectNotNull(found.day, 'temporal:');
      expectEquals(found.payload, 'long payload', 'lob:');
    });

    await report.check('@Convert writes the converter column value', () async {
      final stored = _client.collections['converted_records']!.first;
      expectEquals(stored['shout'], 'QUIET', 'converter toColumn:');
    });
  }

  // ===========================================================================
  // Id and value generation
  // ===========================================================================

  Future<void> _generationSection(ParityReport report) async {
    report.section('id-generation');

    await report.check('uuid @GeneratedValue fills a 36-char id', () async {
      final saved = await _profiles.save(AppProfile()..bio = 'bio');
      expectEquals(saved.id!.length, 36, 'uuid length:');
    });

    await report.check('custom @IdGeneratorType and @ValueGenerationType run', () async {
      final saved = await _custom.save(CustomGenerated());
      expectEquals(saved.id, 'trace-custom_generated', 'custom id:');
      expectEquals(saved.token, 'token-insert', 'custom value:');
    });

    await report.check('save with a caller-assigned @EmbeddedId takes the update path', () async {
      final id = AccountId()
        ..tenant = 'acme'
        ..number = '42';
      // save() decides insert-vs-update from `id != null`, so a new entity with
      // a caller-assigned embedded id is updated and fails (see PARITY).
      await expectThrows<OptimisticLockException>(
        () => _accounts.save(Account()
          ..id = id
          ..balance = 7),
        'save embedded id:',
      );
    });

    await report.check('@EmbeddedId entity is found by its id object', () async {
      final id = AccountId()
        ..tenant = 'acme'
        ..number = '42';
      _client.seed('accounts', [
        {'tenant': 'acme', 'number': '42', 'balance': 7},
      ]);
      final found = await _accounts.findById(id);
      expectNotNull(found, 'findById embedded:');
      expectEquals(found!.balance, 7, 'balance:');
      expectEquals(found.id?.tenant, 'acme', 'embedded tenant:');
    });
  }

  // ===========================================================================
  // Embedded and relationships
  // ===========================================================================

  Future<void> _embeddedAndRelationshipSection(ParityReport report) async {
    report.section('relationships');

    await report.check('metadata exposes embedded and relationship columns', () async {
      final metadata = EntityMetadataRegistry.instance.get<AppUser>();
      expectTrue(metadata.getRelationships().length >= 3, 'relationships: ${metadata.getRelationships().length}');
      expectTrue(
        metadata.getColumns().any((column) => column.getName() == 'city'),
        'embedded Address column missing',
      );
    });

    await report.check('@OneToMany child persists through its own repository', () async {
      final user = expectNotNull(await _users.findByEmail('grace@example.com'));
      final line = await _orders.save(OrderLine()
        ..user = user
        ..sku = 'SKU-1');
      expectNotNull(line.id, 'order line id:');
    });

    await report.check('@OneToOne target persists through its repository', () async {
      final profile = await _profiles.save(AppProfile()..bio = 'linked');
      final user = _user('linked@example.com')..profile = profile;
      final saved = await _users.save(user);
      expectNotNull(saved.profile?.id, 'profile id:');
    });
  }

  // ===========================================================================
  // MongoDB-specific entity annotations
  // ===========================================================================

  Future<void> _mongoSessionSection(ParityReport report) async {
    report.section('mongo-entity');

    await report.check('MongoSession collection comes from @Table', () async {
      final mark = _mark();
      await _sessions.findByUserId('nobody');
      expectEquals(_lastOf(mark, 'find')!.collection, 'mongo_sessions', 'collection:');
    });

    await report.check('@DBField changes the stored field name', () async {
      final saved = await _sessions.save(MongoSession()
        ..userId = 'u-1'
        ..token = 'tok-1'
        ..title = 'Hello');
      final stored = _client.collections['mongo_sessions']!.firstWhere((document) => document['_id'] == saved.id);
      expectEquals(stored['user_id'], 'u-1', 'userId column:');
      expectEquals(stored['session_token'], 'tok-1', 'token column:');
      expectTrue(!stored.containsKey('token'), '@DBField maps token to session_token');
    });

    await report.check('derived query over @DBField property uses the stored name', () async {
      final mark = _mark();
      await _sessions.findByUserId('u-1');
      expectDeepEquals(_lastOf(mark, 'find')!.filter, {'user_id': 'u-1'}, 'filter:');
    });

    await report.check('@Tailable Stream return kind uses the tailable cursor', () async {
      final mark = _mark();
      final rows = await _sessions.findByTitle('Hello').toList();
      expectTrue(rows.isNotEmpty, 'expected at least one streamed session');
      expectNotNull(_lastOf(mark, 'tail'), 'tailable cursor path:');
    });

    await report.check('@DBRef stores the target id and hydrates an identifier stub', () async {
      final owner = await _users.save(_user('ref-owner@example.com', name: 'Ref Owner'));
      final session = await _sessions.save(MongoSession()
        ..userId = 'u-ref'
        ..token = 'tok-ref'
        ..owner = owner
        ..eagerOwner = owner);

      final stored = _client.collections['mongo_sessions']!
          .firstWhere((document) => document['_id'] == session.id);
      expectEquals(stored['owner_id'], owner.id, 'stored reference id:');
      expectEquals(stored['eager_owner_id'], owner.id, 'stored eager reference id:');
      expectTrue(!stored.containsKey('owner'), 'the reference must not embed the target document');

      final loaded = await _sessions.findById(session.id!);
      expectNotNull(loaded?.owner, 'hydrated reference:');
      expectEquals(loaded!.owner!.id, owner.id, 'stub identifier:');
      expectTrue(loaded.owner!.email != 'ref-owner@example.com', 'lazy stub must not carry the full target');
      expectEquals(loaded.eagerOwner?.email, 'ref-owner@example.com', 'eager reference is fully resolved:');
    });

    await report.check('MongoReferenceResolver lazily loads the referenced target', () async {
      final session = (await _sessions.findAll()).firstWhere((row) => row.owner != null);
      final reference = const MongoReferenceResolver().lazy<AppUser>(
        owner: session,
        property: 'owner',
        foreignKey: session.owner?.id,
        repository: _users,
      );
      expectNull(reference.peek(), 'nothing is loaded before get()');
      final resolved = await reference.get();
      expectNotNull(resolved, 'resolved target:');
      expectEquals(resolved!.id, session.owner!.id, 'resolved id:');
      expectTrue(reference.isLoaded(), 'reference caches the result');
    });

    await report.check('field index annotations carry every option', () async {
      final metadata = EntityMetadataRegistry.instance.get<MongoSession>();
      final byName = {for (final index in metadata.getIndexes()) index.getName(): index};
      const dialect = MongoDialect();

      final token = byName['idx_session_token'];
      expectNotNull(token, 'token index:');
      expectTrue(token!.isUnique(), 'token unique:');
      expectTrue(token.getOptions()['sparse'] == true, 'token sparse:');

      final expiry = metadata.getIndexes().firstWhere((index) => index.getColumnList() == 'expires_at');
      expectEquals(expiry.getOptions()['expireAfterSeconds'], 3600, 'ttl:');
      expectTrue(expiry.getOptions()['sparse'] == true, 'ttl sparse:');

      final text = metadata.getIndexes().firstWhere(
        (index) => index.getColumnList().contains('title text') && index.getColumnList().contains('body text'),
      );
      expectDeepEquals(text.getOptions()['weights'], {'title': 5, 'body': 1}, 'text weights:');
      final textQuery = dialect.buildCreateIndexQuery(metadata, text);
      expectTrue(textQuery.contains('"weights": { "title": 5, "body": 1 }'), 'text weights only on text keys: $textQuery');

      final geo = byName['idx_session_location'];
      expectNotNull(geo, 'geo index:');
      expectTrue(geo!.getOptions()['sparse'] == true, 'geo sparse:');
      expectEquals(geo.getOptions()['min'], -180, 'geo min:');
      expectEquals(geo.getOptions()['max'], 180, 'geo max:');
      expectEquals(geo.getOptions()['bits'], 26, 'geo bits:');
      expectTrue(dialect.buildCreateIndexQuery(metadata, geo).contains('"location": "2dsphere"'), 'geo key:');

      final compound = byName['idx_session_user_started']!;
      final compoundQuery = dialect.buildCreateIndexQuery(metadata, compound);
      expectTrue(compoundQuery.contains('"user_id": 1'), 'compound ascending: $compoundQuery');
      expectTrue(compoundQuery.contains('"started_at": -1'), 'compound descending: $compoundQuery');
      expectTrue(compoundQuery.contains('"sparse": true'), 'compound sparse: $compoundQuery');
    });
  }

  // ===========================================================================
  // MongoDialect
  // ===========================================================================

  Future<void> _mongoDialectSection(ParityReport report) async {
    report.section('mongo-dialect');
    const dialect = MongoDialect();
    final users = EntityMetadataRegistry.instance.get<AppUser>();

    QueryCriteria criteriaFor(String property, PartOperator operator, [List<Object?> values = const []]) =>
        QueryCriteria.select(
          metadata: users,
          predicate: PartCriterion(Part(property: property, operator_: operator)),
          values: values,
        );

    await report.check('identity and capabilities', () async {
      expectEquals(dialect.getName(), 'mongodb', 'name:');
      expectTrue(!dialect.isRelational(), 'isRelational:');
      expectEquals(dialect.getTypeMapper().runtimeType.toString(), 'MongoTypeMapper', 'type mapper:');
      expectEquals(dialect.escapeIdentifier('a"b'), 'a\\"b', 'escapeIdentifier:');
    });

    await report.check('empty criteria renders an empty filter', () async {
      expectDeepEquals(dialect.buildFilterDocument(QueryCriteria.select(metadata: users)), {}, 'filter:');
    });

    await report.check('equals / notEquals / ignoreCase render field conditions', () async {
      expectDeepEquals(
        dialect.buildFilterDocument(criteriaFor('email', PartOperator.equals, ['a@b.c'])),
        {'email_address': 'a@b.c'},
        'equals:',
      );
      expectDeepEquals(
        dialect.buildFilterDocument(criteriaFor('email', PartOperator.notEquals, ['a@b.c'])),
        {
          'email_address': {r'$ne': 'a@b.c'},
        },
        'notEquals:',
      );
      expectDeepEquals(
        dialect.buildFilterDocument(criteriaFor('email', PartOperator.notEquals, [null])),
        {
          'email_address': {r'$ne': null},
        },
        'notEquals null:',
      );
      expectDeepEquals(
        dialect.buildFilterDocument(criteriaFor('displayName', PartOperator.equals, ['Ada'])),
        {'display_name': 'Ada'},
        'equals mapped column:',
      );
    });

    await report.check('comparison operators render \$gt/\$gte/\$lt/\$lte', () async {
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('age', PartOperator.greaterThan, [1])), {
        'age': {r'$gt': 1},
      }, 'greaterThan:');
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('age', PartOperator.greaterThanEqual, [1])), {
        'age': {r'$gte': 1},
      }, 'greaterThanEqual:');
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('age', PartOperator.lessThan, [1])), {
        'age': {r'$lt': 1},
      }, 'lessThan:');
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('age', PartOperator.lessThanEqual, [1])), {
        'age': {r'$lte': 1},
      }, 'lessThanEqual:');
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('createdAt', PartOperator.after, [DateTime.utc(2024)])), {
        'created_at': {r'$gt': DateTime.utc(2024)},
      }, 'after:');
    });

    await report.check('pattern operators render escaped regexes', () async {
      expectDeepEquals(
        dialect.buildFilterDocument(criteriaFor('displayName', PartOperator.containing, ['a.b'])),
        {
          'display_name': {r'$regex': 'a\\.b'},
        },
        'containing:',
      );
      expectDeepEquals(
        dialect.buildFilterDocument(criteriaFor('displayName', PartOperator.notContaining, ['a'])),
        {
          'display_name': {
            r'$not': {r'$regex': 'a'},
          },
        },
        'notContaining:',
      );
    });

    await report.check('boolean and null operators consume no values', () async {
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('active', PartOperator.isTrue)), {
        'active': true,
      }, 'isTrue:');
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('active', PartOperator.isFalse)), {
        'active': false,
      }, 'isFalse:');
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('age', PartOperator.isNull)), {
        'age': null,
      }, 'isNull:');
      expectDeepEquals(dialect.buildFilterDocument(criteriaFor('age', PartOperator.isNotNull)), {
        'age': {r'$ne': null},
      }, 'isNotNull:');
    });

    await report.check('AND merges flat, OR wraps in \$or', () async {
      final andCriteria = QueryCriteria.select(
        metadata: users,
        predicate: CompositeCriterion.and([
          PartCriterion(Part(property: 'age', operator_: PartOperator.greaterThanEqual)),
          PartCriterion(Part(property: 'age', operator_: PartOperator.lessThanEqual)),
        ]),
        values: [18, 65],
      );
      expectDeepEquals(dialect.buildFilterDocument(andCriteria), {
        'age': {r'$gte': 18, r'$lte': 65},
      }, 'and:');

      final orCriteria = QueryCriteria.select(
        metadata: users,
        predicate: CompositeCriterion.or([
          PartCriterion(Part(property: 'email', operator_: PartOperator.equals)),
          PartCriterion(Part(property: 'displayName', operator_: PartOperator.equals)),
        ]),
        values: ['a', 'b'],
      );
      expectDeepEquals(dialect.buildFilterDocument(orCriteria), {
        r'$or': [
          {'email_address': 'a'},
          {'display_name': 'b'},
        ],
      }, 'or:');
    });

    await report.check('sort document uses 1/-1', () async {
      expectDeepEquals(
        dialect.buildSortDocument(Sort.by([SortOrder.desc('createdAt'), SortOrder.asc('email')]), users),
        {'created_at': -1, 'email_address': 1},
        'sort:',
      );
    });

    await report.check('insert / update / id-filter documents', () async {
      expectDeepEquals(dialect.buildInsertDocument(users, {'_id': '1', 'age': 3}), {'_id': '1', 'age': 3}, 'insert:');
      expectDeepEquals(dialect.buildUpdateDocument(users, {'age': 3}), {
        r'$set': {'age': 3},
      }, 'update:');
      expectDeepEquals(dialect.buildIdFilter(users, '1', 2), {'_id': '1', 'version': 2}, 'id filter:');
      expectDeepEquals(dialect.buildIdFilter(users, '1', null), {'_id': '1'}, 'id filter without version:');
    });

    await report.check('renderQuery covers select, count, delete and update', () async {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'age', operator_: PartOperator.greaterThanEqual)),
        values: [18],
        sort: Sort.by([SortOrder.desc('age')]),
        limit: 5,
      );
      final rendered = dialect.renderQuery(criteria);
      expectTrue(rendered.getSql().startsWith('db.app_users.find('), 'select: ${rendered.getSql()}');
      expectTrue(rendered.getSql().contains('.sort('), 'select sort: ${rendered.getSql()}');
      expectTrue(rendered.getSql().contains('.limit(5)'), 'select limit: ${rendered.getSql()}');
      expectDeepEquals(rendered.getDocument(), {'age': {r'$gte': 18}}, 'select document:');

      final count = dialect.renderQuery(QueryCriteria.count(metadata: users));
      expectTrue(count.getSql().startsWith('db.app_users.countDocuments('), 'count: ${count.getSql()}');

      final delete = dialect.renderQuery(QueryCriteria.delete(
        metadata: users,
        predicate: PartCriterion(Part(property: 'age', operator_: PartOperator.equals)),
        values: [1],
      ));
      expectTrue(delete.getSql().startsWith('db.app_users.deleteMany('), 'delete: ${delete.getSql()}');

      final update = dialect.renderQuery(QueryCriteria(
        metadata: users,
        type: QueryType.update,
        predicate: PartCriterion(Part(property: 'age', operator_: PartOperator.equals)),
        values: [1],
      ));
      expectTrue(update.getSql().contains('updateMany'), 'update: ${update.getSql()}');
      expectTrue(update.getSql().contains(r'{ $set: {...} }'), 'update set placeholder: ${update.getSql()}');
    });

    await report.check('DDL renderings are mongo shell diagnostics', () async {
      expectEquals(dialect.buildCreateTableQuery(users), 'db.createCollection("app_users")', 'create table:');
      expectEquals(dialect.buildDropTableQuery(users), 'db.app_users.drop()', 'drop table:');
      expectTrue(dialect.buildInsertQuery(users).startsWith('db.app_users.insertOne('), 'insert query:');
      expectTrue(dialect.buildUpdateQuery(users).contains('updateOne('), 'update query:');
      expectTrue(dialect.buildDeleteQuery(users).contains('deleteOne('), 'delete query:');

      final createIndex = dialect.buildCreateIndexQuery(
        users,
        const EntityIndex(name: 'idx_email', columnList: 'email_address', unique: true),
      );
      expectTrue(createIndex.contains('createIndex'), 'createIndex: $createIndex');
      expectTrue(createIndex.contains('"email_address": 1'), 'index key: $createIndex');
      expectTrue(createIndex.contains('"unique": true'), 'index unique: $createIndex');
    });

    await report.check('formatDebugDocument renders shell-like documents', () async {
      expectEquals(
        AbstractDocumentDialect.formatDebugDocument({
          'age': {r'$gte': 18},
          'active': true,
        }),
        '{ "age": { "\$gte": 18 }, "active": true }',
        'document:',
      );
      expectEquals(
        AbstractDocumentDialect.formatDebugDocument([DateTime.utc(2025, 1, 1)]),
        '[ ISODate("2025-01-01T00:00:00.000Z") ]',
        'date list:',
      );
      expectEquals(AbstractDocumentDialect.debugDocument(null), 'null', 'null:');
    });

    await report.check('relationship property paths resolve through join columns', () async {
      final criteria = QueryCriteria.select(
        metadata: users,
        predicate: PartCriterion(Part(property: 'profile.bio', operator_: PartOperator.equals)),
        values: ['x'],
      );
      expectDeepEquals(
        dialect.buildFilterDocument(criteria),
        {'profile_id.bio': 'x'},
        'nested path:',
      );
    });
  }

  // ===========================================================================
  // MongoCriteria
  // ===========================================================================

  Future<void> _mongoCriteriaSection(ParityReport report) async {
    report.section('mongo-criteria');

    await report.check('fluent filter accumulates and merges operators', () async {
      final filter = MongoCriteria()
          .eq('status', 'active')
          .gte('age', 18)
          .lt('age', 65)
          .inList('role', ['admin', 'editor'])
          .exists('token')
          .build();
      expectDeepEquals(filter, {
        'status': 'active',
        'age': {r'$gte': 18, r'$lt': 65},
        'role': {r'$in': ['admin', 'editor']},
        'token': {r'$exists': true},
      }, 'filter:');
    });

    await report.check('eq preserves an earlier operator as \$eq', () async {
      expectDeepEquals(MongoCriteria().gte('age', 18).eq('age', 20).build(), {
        'age': {r'$gte': 18, r'$eq': 20},
      }, 'filter:');
    });

    await report.check('pattern helpers escape and anchor', () async {
      expectDeepEquals(MongoCriteria().contains('name', 'a.b').build(), {
        'name': {r'$regex': 'a\\.b'},
      }, 'contains:');
      expectDeepEquals(MongoCriteria().startsWith('name', 'Ab', ignoreCase: true).build(), {
        'name': {r'$regex': '^Ab', r'$options': 'i'},
      }, 'startsWith:');
      expectDeepEquals(MongoCriteria().endsWith('name', 'z').build(), {
        'name': {r'$regex': 'z\$'},
      }, 'endsWith:');
      expectDeepEquals(MongoCriteria().regex('name', '^x', options: 'm').build(), {
        'name': {r'$regex': '^x', r'$options': 'm'},
      }, 'regex:');
    });

    await report.check('null helpers and various operators', () async {
      expectDeepEquals(MongoCriteria().isNull('a').isNotNull('b').ne('c', 1).between('d', 1, 2).notIn('e', [3]).build(), {
        'a': null,
        'b': {r'$ne': null},
        'c': {r'$ne': 1},
        'd': {r'$gte': 1, r'$lte': 2},
        'e': {r'$nin': [3]},
      }, 'filter:');
    });

    await report.check('and / or / raw compose filters', () async {
      final andFilter = MongoCriteria().eq('a', 1).and(MongoCriteria().gte('b', 2)).build();
      expectDeepEquals(andFilter, {
        'a': 1,
        'b': {r'$gte': 2},
      }, 'and:');

      final orFilter = MongoCriteria().eq('a', 1).or(MongoCriteria().eq('b', 2)).build();
      expectDeepEquals(orFilter, {
        r'$or': [
          {'a': 1},
          {'b': 2},
        ],
      }, 'or:');

      final rawFilter = MongoCriteria().raw({r'$expr': {r'$gt': [r'$a', 1]}}).build();
      expectDeepEquals(rawFilter, {
        r'$expr': {r'$gt': [r'$a', 1]},
      }, 'raw:');
    });

    await report.check('build copies and isEmpty reflects state', () async {
      final criteria = MongoCriteria();
      expectTrue(criteria.isEmpty(), 'empty:');
      criteria.eq('a', 1);
      expectTrue(!criteria.isEmpty(), 'not empty:');
      final built = criteria.build();
      built['a'] = 99;
      expectEquals(criteria.build()['a'], 1, 'build must return a copy:');
    });
  }

  // ===========================================================================
  // MongoUpdate
  // ===========================================================================

  Future<void> _mongoUpdateSection(ParityReport report) async {
    report.section('mongo-update');

    await report.check('every fluent update operator accumulates', () async {
      final update = MongoUpdate()
          .set('a', 1)
          .setOnInsert('b', 2)
          .unset('c')
          .inc('d', 3)
          .mul('e', 2)
          .min('f', 1)
          .max('g', 9)
          .rename('h', 'i')
          .currentDate('j')
          .push('k', 1)
          .pushEach('l', [1, 2])
          .addToSet('m', 1)
          .addToSetEach('n', [1, 2])
          .pull('o', 1)
          .pullAll('p', [1, 2])
          .popFirst('q')
          .popLast('r')
          .build();

      expectDeepEquals(update, {
        r'$set': {'a': 1},
        r'$setOnInsert': {'b': 2},
        r'$unset': {'c': ''},
        r'$inc': {'d': 3},
        r'$mul': {'e': 2},
        r'$min': {'f': 1},
        r'$max': {'g': 9},
        r'$rename': {'h': 'i'},
        r'$currentDate': {
          'j': {r'$type': 'date'},
        },
        r'$push': {
          'k': 1,
          'l': {
            r'$each': [1, 2],
          },
        },
        r'$addToSet': {
          'm': 1,
          'n': {
            r'$each': [1, 2],
          },
        },
        r'$pull': {'o': 1},
        r'$pullAll': {
          'p': [1, 2],
        },
        r'$pop': {'q': -1, 'r': 1},
      }, 'update:');
    });

    await report.check('raw merges operator documents', () async {
      expectDeepEquals(MongoUpdate().set('a', 1).raw({
        r'$set': {'b': 2},
        r'$bit': {'c': {r'and': 1}},
      }).build(), {
        r'$set': {'a': 1, 'b': 2},
        r'$bit': {
          'c': {r'and': 1},
        },
      }, 'update:');
    });

    await report.check('build copies and isEmpty reflects state', () async {
      final update = MongoUpdate();
      expectTrue(update.isEmpty(), 'empty:');
      update.set('a', 1);
      expectTrue(!update.isEmpty(), 'not empty:');
      final built = update.build();
      (built[r'$set'] as Map)['a'] = 2;
      expectEquals((update.build()[r'$set'] as Map)['a'], 1, 'build must return a copy:');
    });
  }

  // ===========================================================================
  // MongoAggregation
  // ===========================================================================

  Future<void> _mongoAggregationSection(ParityReport report) async {
    report.section('mongo-aggregation');

    await report.check('typed stages are appended in order', () async {
      final pipeline = MongoAggregation()
          .match(MongoCriteria().eq('status', 'paid'))
          .group(r'$customerId', {
            'total': {r'$sum': r'$amount'},
          })
          .sort({'total': -1})
          .skip(5)
          .limit(10)
          .project({'total': 1})
          .unwind(r'$items', includeArrayIndex: 'index', preserveNullAndEmptyArrays: true)
          .lookup(from: 'customers', as: 'customer', localField: 'customerId', foreignField: '_id')
          .addStage(r'$out', 'summary')
          .build();

      expectEquals(pipeline.length, 9, 'stages:');
      expectDeepEquals(pipeline[0], {
        r'$match': {'status': 'paid'},
      }, 'match:');
      expectDeepEquals(pipeline[1], {
        r'$group': {
          '_id': r'$customerId',
          'total': {r'$sum': r'$amount'},
        },
      }, 'group:');
      expectDeepEquals(pipeline[2], {
        r'$sort': {'total': -1},
      }, 'sort:');
      expectDeepEquals(pipeline[3], {r'$skip': 5}, 'skip:');
      expectDeepEquals(pipeline[4], {r'$limit': 10}, 'limit:');
      expectDeepEquals(pipeline[5], {
        r'$project': {'total': 1},
      }, 'project:');
      expectDeepEquals(pipeline[6], {
        r'$unwind': {
          'path': r'$items',
          'includeArrayIndex': 'index',
          'preserveNullAndEmptyArrays': true,
        },
      }, 'unwind:');
      expectDeepEquals(pipeline[7], {
        r'$lookup': {
          'from': 'customers',
          'as': 'customer',
          'localField': 'customerId',
          'foreignField': '_id',
        },
      }, 'lookup:');
      expectDeepEquals(pipeline[8], {r'$out': 'summary'}, 'addStage:');
    });

    await report.check('unwind shorthand, match with a map and size/isEmpty', () async {
      final pipeline = MongoAggregation();
      expectTrue(pipeline.isEmpty(), 'empty:');
      pipeline
          .match({'a': 1})
          .unwind('tags')
          .limit(0)
          .skip(0);
      expectEquals(pipeline.size(), 4, 'size:');
      expectDeepEquals(pipeline.build()[1], {r'$unwind': r'$tags'}, 'unwind shorthand:');
      expectTrue(!pipeline.isEmpty(), 'not empty:');
    });

    await report.check('negative limit and skip are rejected', () async {
      await expectThrows<IllegalArgumentException>(() => MongoAggregation().limit(-1), 'limit:');
      await expectThrows<IllegalArgumentException>(() => MongoAggregation().skip(-1), 'skip:');
    });

    await report.check('lookup argument validation', () async {
      await expectThrows<IllegalArgumentException>(
        () => MongoAggregation().lookup(from: 'x', as: 'y'),
        'missing join fields:',
      );
      await expectThrows<IllegalArgumentException>(
        () => MongoAggregation().lookup(
          from: 'x',
          as: 'y',
          localField: 'a',
          foreignField: 'b',
          pipeline: [
            {r'$match': {}},
          ],
        ),
        'pipeline plus join fields:',
      );
    });
  }

  // ===========================================================================
  // MongoIndexSpecification
  // ===========================================================================

  Future<void> _mongoIndexSection(ParityReport report) async {
    report.section('mongo-index');

    await report.check('single-field index renders keys and options', () async {
      final spec = MongoIndexSpecification.indexed(
        'sessions',
        'session_token',
        const Indexed(name: 'idx_token', unique: true, sparse: true, expireAfterSeconds: 60),
      );
      expectEquals(spec.getCollection(), 'sessions', 'collection:');
      expectDeepEquals(spec.getKeys(), {'session_token': 1}, 'keys:');
      expectEquals(spec.getName(), 'idx_token', 'name:');
      expectTrue(spec.isUnique(), 'unique:');
      expectTrue(spec.isSparse(), 'sparse:');
      expectEquals(spec.getExpireAfterSeconds(), 60, 'ttl:');
      expectEquals(
        spec.render(),
        'db.sessions.createIndex({ "session_token": 1 }, '
        '{ "name": "idx_token", "unique": true, "sparse": true, "expireAfterSeconds": 60 })',
        'render:',
      );
    });

    await report.check('compound index parses its definition', () async {
      final spec = MongoIndexSpecification.compound(
        'users',
        const CompoundIndex(name: 'idx_name', def: "{'lastName': 1, 'firstName': -1}", unique: true),
      );
      expectDeepEquals(spec.getKeys(), {'lastName': 1, 'firstName': -1}, 'keys:');
      expectEquals(spec.getName(), 'idx_name', 'name:');
      expectTrue(spec.isUnique(), 'unique:');
      expectTrue(spec.toOptions().containsKey('unique'), 'options:');
    });

    await report.check('text index collects keys and weights', () async {
      final spec = MongoIndexSpecification.text('articles', {
        'title': const TextIndexed(5),
        'body': const TextIndexed(),
      }, name: 'idx_text');
      expectDeepEquals(spec.getKeys(), {'title': 'text', 'body': 'text'}, 'keys:');
      expectDeepEquals(spec.getWeights(), {'title': 5, 'body': 1}, 'weights:');
      expectEquals(spec.getName(), 'idx_text', 'name:');
    });

    await report.check('geospatial index uses 2dsphere', () async {
      final spec = MongoIndexSpecification.geoSpatial('places', 'location');
      expectDeepEquals(spec.getKeys(), {'location': '2dsphere'}, 'keys:');
      expectTrue(spec.toOptions().isEmpty, 'options:');
    });

    await report.check('parseCompoundDef accepts shell and short forms', () async {
      expectDeepEquals(MongoIndexSpecification.parseCompoundDef("{'a': 1, 'b': -1}"), {'a': 1, 'b': -1}, 'shell:');
      expectDeepEquals(MongoIndexSpecification.parseCompoundDef('a:1,b:text'), {'a': 1, 'b': 'text'}, 'short:');
    });

    await report.check('invalid definitions are rejected', () async {
      await expectThrows<IllegalArgumentException>(
        () => MongoIndexSpecification.parseCompoundDef('a'),
        'missing colon:',
      );
      await expectThrows<IllegalArgumentException>(
        () => MongoIndexSpecification.parseCompoundDef('{}'),
        'no keys:',
      );
      await expectThrows<IllegalArgumentException>(
        () => MongoIndexSpecification.parseCompoundDef('a:'),
        'empty direction:',
      );
      await expectThrows<IllegalArgumentException>(
        () => MongoIndexSpecification(collection: 'x', keys: const {}),
        'empty keys:',
      );
    });
  }

  // ===========================================================================
  // Mongo annotations
  // ===========================================================================

  Future<void> _mongoAnnotationSection(ParityReport report) async {
    report.section('mongo-annotations');

    await report.check('Document and DBField expose their values', () async {
      expectEquals(const Document('users').getCollection(), 'users', 'collection:');
      expectNull(const Document().getCollection(), 'default collection:');
      expectEquals(const DBField('email_address').getName(), 'email_address', 'field:');
      expectNull(const DBField().getName(), 'default field:');
      expectEquals(const Document('a'), const Document('a'), 'document equality:');
      expectTrue(const Document('a') != const Document('b'), 'document inequality:');
    });

    await report.check('marker and option annotations carry their settings', () async {
      expectEquals(const DBRef(), const DBRef(), 'DBRef equality:');
      expectEquals(const GeoSpatialIndexed(), const GeoSpatialIndexed(), 'geo equality:');
      expectEquals(const Tailable(), const Tailable(), 'tailable equality:');

      const indexed = Indexed(name: 'idx', unique: true, sparse: true, expireAfterSeconds: 30);
      expectEquals(indexed.name, 'idx', 'indexed name:');
      expectTrue(indexed.unique, 'indexed unique:');
      expectTrue(indexed.sparse, 'indexed sparse:');
      expectEquals(indexed.expireAfterSeconds, 30, 'indexed ttl:');
      expectTrue(indexed == const Indexed(name: 'idx', unique: true, sparse: true, expireAfterSeconds: 30), 'indexed equality:');

      const compound = CompoundIndex(name: 'c', def: 'a:1', unique: true);
      expectEquals(compound.def, 'a:1', 'compound def:');
      expectTrue(compound.unique, 'compound unique:');

      expectEquals(const TextIndexed(3).getWeight(), 3, 'text weight:');
    });
  }

  // ===========================================================================
  // MongoTemplate + aggregation executor
  // ===========================================================================

  Future<void> _mongoTemplateSection(ParityReport report) async {
    report.section('mongo-template');
    final client = RecordingDocumentClient();
    final template = MongoTemplate(client, executor: const RecordingAggregationExecutor());

    await report.check('insert / find / findOne / count', () async {
      await template.insert('people', {'name': 'Ada', 'age': 36, 'role': 'admin'});
      await template.insert('people', {'name': 'Bob', 'age': 20, 'role': 'editor'});
      await template.insert('people', {'name': 'Cy', 'age': 20, 'role': 'admin'});

      final all = await template.find('people');
      expectEquals(all.length, 3, 'all:');

      final adults = await template.find('people', criteria: MongoCriteria().gte('age', 30));
      expectEquals(adults.length, 1, 'adults:');

      final sorted = await template.find('people', sort: {'age': -1, 'name': 1}, limit: 2);
      expectEquals(sorted.first['name'], 'Ada', 'sorted first:');

      final one = await template.findOne('people', MongoCriteria().eq('role', 'editor'));
      expectNotNull(one, 'findOne:');
      expectEquals(one!['name'], 'Bob', 'findOne name:');

      expectEquals(await template.count('people'), 3, 'count:');
      expectEquals(await template.count('people', MongoCriteria().eq('role', 'admin')), 2, 'count filter:');
    });

    await report.check('update / distinct / delete', () async {
      final affected = await template.update(
        'people',
        MongoCriteria().eq('role', 'admin'),
        MongoUpdate().set('role', 'owner').inc('age', 1),
      );
      expectEquals(affected, 2, 'updated:');
      final distinct = await template.distinct('people', 'role');
      expectTrue(distinct.contains('owner'), 'distinct roles: $distinct');

      final deleted = await template.delete('people', MongoCriteria().eq('name', 'Bob'));
      expectEquals(deleted, 1, 'deleted:');
      expectEquals(await template.count('people'), 2, 'count after delete:');
    });

    await report.check('aggregate runs the pipeline through the executor', () async {
      final pipeline = MongoAggregation()
          .group(r'$role', {
            'total': {r'$sum': 1},
          })
          .sort({'total': -1});
      final result = await template.aggregate('people', pipeline);
      expectTrue(result.isNotEmpty, 'aggregation result:');
      expectTrue(client.recorder.ofKind('aggregate').isNotEmpty, 'aggregate recorded:');
      expectTrue(result.every((row) => row.containsKey('_id')), 'group keys: $result');
    });

    await report.check('aggregate can be explicitly rejected', () async {
      final plain = MongoTemplate(
        RecordingDocumentClient(),
        executor: const UnsupportedMongoAggregationExecutor(),
      );
      await expectThrows<UnsupportedOperationException>(
        () => plain.aggregate('people', MongoAggregation().limit(1)),
        'no executor:',
      );
    });

    await report.check('tail streams through a tailable-capable client', () async {
      client.seed('logs', [
        {'_id': 'l1', 'level': 'error'},
        {'_id': 'l2', 'level': 'info'},
      ]);
      final rows = await template
          .tail('logs', criteria: MongoCriteria().eq('level', 'error'), awaitData: true, maxAwaitTimeMS: 20)
          .take(1)
          .toList();
      expectEquals(rows.length, 1, 'tailed rows:');
      expectEquals(rows.single['_id'], 'l1', 'tailed id:');

      final tail = client.recorder.ofKind('tail').last;
      expectDeepEquals(tail.filter, {'level': 'error'}, 'tail filter:');
      expectEquals(tail.extra.first, true, 'awaitData routed:');
      expectEquals(tail.extra.last, 20, 'maxAwaitTimeMS routed:');
    });

    await report.check('template operations are recorded as document operations', () async {
      final kinds = client.recorder.operations.map((operation) => operation.kind).toSet();
      expectTrue(kinds.contains('insert'), 'insert recorded: $kinds');
      expectTrue(kinds.contains('find'), 'find recorded: $kinds');
      expectTrue(kinds.contains('update'), 'update recorded: $kinds');
      expectTrue(kinds.contains('delete'), 'delete recorded: $kinds');
      expectTrue(kinds.contains('count'), 'count recorded: $kinds');
    });

    await report.check('aggregation executor supports unwind, project and lookup', () async {
      final executorClient = RecordingDocumentClient();
      executorClient.seed('orders', [
        {'_id': 'o1', 'user': 'u1', 'tags': ['a', 'b'], 'total': 10},
        {'_id': 'o2', 'user': 'u1', 'tags': ['c'], 'total': 5},
      ]);
      executorClient.seed('users', [
        {'_id': 'u1', 'name': 'Ada'},
      ]);
      final executor = const RecordingAggregationExecutor();
      final pipeline = MongoAggregation()
          .unwind('tags')
          .lookup(from: 'users', as: 'owner', localField: 'user', foreignField: '_id')
          .project({'tags': 1, 'owner.name': 1})
          .sort({'tags': 1})
          .build();
      final rows = await executor.execute('orders', pipeline, executorClient);
      expectEquals(rows.length, 3, 'unwound rows:');
      expectTrue(rows.every((row) => row.containsKey('tags')), 'projected tags: $rows');
    });
  }

  // ===========================================================================
  // Cache
  // ===========================================================================

  Future<void> _cacheSection(ParityReport report) async {
    report.section('cache');
    final backing = RecordingDocumentClient();
    backing.seed('cached_items', [
      {'_id': '1', 'kind': 'a'},
      {'_id': '2', 'kind': 'b'},
    ]);
    final cache = DefaultRepositoryCache();
    final caching = CachingDatabaseClient(delegate: backing, cache: cache);

    await report.check('document reads are cached', () async {
      final first = await caching.findDocuments('cached_items', {'kind': 'a'});
      final second = await caching.findDocuments('cached_items', {'kind': 'a'});
      expectEquals(first.length, 1, 'first:');
      expectEquals(second.length, 1, 'second:');
      expectEquals(backing.recorder.ofKind('find').length, 1, 'delegate calls:');
      expectEquals(cache.getSize(), 1, 'cache size:');
    });

    await report.check('counts are cached separately', () async {
      await caching.countDocuments('cached_items', {'kind': 'a'});
      await caching.countDocuments('cached_items', {'kind': 'a'});
      expectEquals(backing.recorder.ofKind('count').length, 1, 'delegate calls:');
    });

    await report.check('writes evict cached reads', () async {
      await caching.insertDocument('cached_items', {'kind': 'c'});
      expectEquals(cache.getSize(), 0, 'cache after write:');
      await caching.findDocuments('cached_items', {'kind': 'a'});
      expectEquals(backing.recorder.ofKind('find').length, 2, 'delegate calls after eviction:');
    });
  }

  // ===========================================================================
  // Tenancy
  // ===========================================================================

  Future<void> _tenancySection(ParityReport report) async {
    report.section('tenancy');
    final backing = RecordingDocumentClient();
    final tenantClient = TenantAwareDatabaseClient(
      delegate: backing,
      resolver: const FixedTenantResolver('acme'),
    );

    await report.check('inserts gain the tenant field', () async {
      await tenantClient.insertDocument('tenant_items', {'name': 'x'});
      expectEquals(
        backing.collections['tenant_items']!.single['tenant_id'],
        'acme',
        'tenant field:',
      );
    });

    await report.check('reads and writes are tenant-scoped', () async {
      await tenantClient.findDocuments('tenant_items', {'name': 'x'});
      expectDeepEquals(backing.recorder.ofKind('find').last.filter, {
        'name': 'x',
        'tenant_id': 'acme',
      }, 'find filter:');

      await tenantClient.updateDocuments('tenant_items', {'name': 'x'}, {
        r'$set': {'name': 'y'},
      });
      expectDeepEquals(backing.recorder.ofKind('update').last.filter, {
        'name': 'x',
        'tenant_id': 'acme',
      }, 'update filter:');

      await tenantClient.deleteDocuments('tenant_items', {'name': 'x'});
      expectDeepEquals(backing.recorder.ofKind('delete').last.filter, {
        'name': 'x',
        'tenant_id': 'acme',
      }, 'delete filter:');

      await tenantClient.countDocuments('tenant_items', {});
      expectDeepEquals(backing.recorder.ofKind('count').last.filter, {'tenant_id': 'acme'}, 'count filter:');
    });

    await report.check('ambient TenantContext scopes operations', () async {
      final ambient = RecordingDocumentClient();
      final client = TenantAwareDatabaseClient(delegate: ambient);
      await TenantContext.run('globex', () async {
        await client.findDocuments('items', {'a': 1});
      });
      expectDeepEquals(ambient.recorder.ofKind('find').last.filter, {
        'a': 1,
        'tenant_id': 'globex',
      }, 'ambient filter:');
      expectNull(TenantContext.getCurrent(), 'tenant after run:');
    });

    await report.check('no tenant leaves filters untouched', () async {
      final plain = RecordingDocumentClient();
      final client = TenantAwareDatabaseClient(delegate: plain);
      await client.findDocuments('items', {'a': 1});
      expectDeepEquals(plain.recorder.ofKind('find').last.filter, {'a': 1}, 'unscoped filter:');
    });
  }

  // ===========================================================================
  // Transactions
  // ===========================================================================

  Future<void> _transactionSection(ParityReport report) async {
    report.section('transactional');

    await report.check('service methods run over document repositories', () async {
      final begins = _client.beginCount;
      final commits = _client.commitCount;
      final saved = await _catalog.register('tx-commit@example.com', 'Tx', 30);
      expectNotNull(saved.id, 'saved id:');
      expectNotNull(await _users.findByEmail('tx-commit@example.com'), 'stored document:');
      expectTrue(_client.beginCount > begins, 'transaction began: ${_client.beginCount}');
      expectTrue(_client.commitCount > commits, 'transaction committed: ${_client.commitCount}');
    });

    await report.check('transaction manager commits and rolls back on the document client', () async {
      final client = RecordingDocumentClient();
      final manager = DataSourceTransactionManager(
        DefaultConnectionPool(clientFactory: () async => client),
      );

      final commitStatus = await manager.getTransaction(const DefaultTransactionDefinition(readOnly: true));
      expectEquals(client.readOnlyFlag, true, 'read-only hint:');
      await client.insertDocument('tx', {'_id': '1'});
      await manager.commit(commitStatus);
      expectEquals(client.commitCount, 1, 'commit count:');
      expectEquals(client.sizeOf('tx'), 1, 'committed document:');

      final rollbackStatus = await manager.getTransaction(const DefaultTransactionDefinition());
      await client.insertDocument('tx', {'_id': '2'});
      await manager.rollback(rollbackStatus);
      expectEquals(client.rollbackCount, 1, 'rollback count:');
      expectEquals(client.sizeOf('tx'), 1, 'document count after rollback:');
    });

    await report.check('savepoint rollback keeps the outer transaction', () async {
      final client = RecordingDocumentClient();
      await client.beginTransaction();
      await client.insertDocument('items', {'_id': '1'});
      await client.createSavepoint('sp1');
      await client.insertDocument('items', {'_id': '2'});
      await client.rollbackToSavepoint('sp1');
      expectEquals(client.sizeOf('items'), 1, 'items after savepoint rollback:');
      await client.releaseSavepoint('sp1');
      await client.commitTransaction();
      expectTrue(!client.inTransaction, 'transaction open:');
      expectTrue(client.savepointNames.isEmpty, 'savepoints:');
    });
  }

  // ===========================================================================
  // Persistence context
  // ===========================================================================

  Future<void> _persistenceSection(ParityReport report) async {
    report.section('persistence');

    await report.check('a persistence context defers and flushes saves', () async {
      final context = DefaultPersistenceContext();
      final unitOfWork = UnitOfWork(context);

      final saved = await unitOfWork.runAndFlush(
        (ctx) async {
          expectTrue(PersistenceContextHolder.hasActiveContext(), 'active context:');
          final entity = await _users.save(_user('pc@example.com'));
          expectTrue(ctx.contains(entity), 'context.contains:');
          expectNull(entity.id, 'id before flush:');
          expectEquals(ctx.getState(entity), EntityState.pending, 'state before flush:');
          return entity;
        },
        () => _users.flush(),
      );

      expectNotNull(saved.id, 'id after flush:');
      expectEquals(context.getState(saved), EntityState.managed, 'state after flush:');
      expectTrue(!PersistenceContextHolder.hasActiveContext(), 'context after run:');
      expectNotNull(await _users.findById(saved.id!), 'reloaded:');
    });
  }

  // ===========================================================================
  // PartTree / Example
  // ===========================================================================

  Future<void> _partTreeSection(ParityReport report) async {
    report.section('part-tree');
    final users = EntityMetadataRegistry.instance.get<AppUser>();

    await report.check('parses subject, predicate, order and limit', () async {
      final tree = PartTree.parse(
        'findTop5ByAgeGreaterThanAndDisplayNameContainingOrderByAgeDesc',
        metadata: users,
        metadataResolver: (name) => users,
      );
      expectEquals(tree.getLimit(), 5, 'limit:');
      expectEquals(tree.getParameterCount(), 2, 'parameter count:');
      expectTrue(tree.getSort().isSorted(), 'sort:');
      expectEquals(tree.getSort().toList().first.property, 'age', 'sort property:');
      expectNotNull(tree.getPredicate(), 'predicate:');
      expectEquals(tree.getParts().length, 2, 'parts:');
    });

    await report.check('rejects an unknown subject', () async {
      await expectThrows<QueryDerivationException>(
        () => PartTree.parse('tailSessions', metadata: users, metadataResolver: (name) => users),
        'invalid:',
      );
    });
  }

  Future<void> _exampleSection(ParityReport report) async {
    report.section('example-query');

    await report.check('Example.of keeps the probe and matcher', () async {
      final example = Example.of(AppUser()..email = 'ada@example.com');
      expectEquals(example.getProbe().email, 'ada@example.com', 'probe:');
      expectNotNull(example.getMatcher(), 'matcher:');
    });

    await report.check('example execution returns matching rows', () async {
      await _users.save(AppUser()..email = 'example-probe@example.com');
      final example = Example.of(AppUser()..email = 'example-probe@example.com');
      final rows = await _users.findAllByExample(example);
      expectTrue(rows.isNotEmpty, 'example query returned no rows');
    });
  }

  // ===========================================================================
  // Annotation value objects
  // ===========================================================================

  Future<void> _annotationSection(ParityReport report) async {
    report.section('annotations');

    await report.check('query-advanced annotations carry their values', () async {
      expectEquals(const Lock(LockModeType.pessimisticWrite).getValue(), LockModeType.pessimisticWrite, 'lock:');
      const graph = EntityGraph(attributePaths: ['profile', 'lines']);
      expectDeepEquals(graph.attributePaths, ['profile', 'lines'], 'graph:');
      const hint = QueryHint(name: 'maxTimeMS', value: '500');
      expectEquals(hint.name, 'maxTimeMS', 'hint name:');
      expectEquals(hint.value, '500', 'hint value:');
      expectEquals(const QueryHints([hint]).value.length, 1, 'hints:');
      expectEquals(const Procedure(procedureName: 'p').procedureName, 'p', 'procedure:');
    });

    await report.check('entity-level annotations carry their values', () async {
      final override = AttributeOverride(name: 'city', column: const Column(name: 'town'));
      expectEquals(override.name, 'city', 'override name:');
      expectEquals(override.column.name, 'town', 'override column:');
      expectEquals(AttributeOverrides([override]).overrides.length, 1, 'overrides:');
      expectEquals(const EntityListeners([ClassType<AppUser>()]).listeners.length, 1, 'listeners:');
    });

    await report.check('collection and marker annotations carry their values', () async {
      const mapped = MappedCollection(name: 'nicknames');
      expectEquals(mapped.name, 'nicknames', 'mapped collection:');
      const many = ManyToMany(targetEntity: ClassType<AppUser>(), joinTable: 'user_roles', orphanRemoval: true);
      expectTrue(many.orphanRemoval, 'orphanRemoval:');
      expectEquals(many.joinTable, 'user_roles', 'joinTable:');
      expectEquals(const SchemaMigration('v1').name, 'v1', 'schema migration:');
      expectEquals(NamedQueries([const NamedQuery(name: 'a', query: 'q')]).queries.length, 1, 'named queries:');
    });

    await report.check('enums expose their documented constants', () async {
      expectTrue(Propagation.values.contains(Propagation.requiresNew), 'propagation:');
      expectTrue(Isolation.values.contains(Isolation.readCommitted), 'isolation:');
      expectTrue(InheritanceType.values.contains(InheritanceType.joined), 'inheritance:');
      expectTrue(EnumType.values.contains(EnumType.ordinal), 'enum type:');
      expectTrue(TemporalType.values.contains(TemporalType.timestamp), 'temporal:');
      expectTrue(GenerationStrategy.values.contains(GenerationStrategy.autoIncrement), 'generation:');
      expectTrue(CascadeType.values.contains(CascadeType.remove), 'cascade:');
      expectTrue(FetchType.values.contains(FetchType.lazy), 'fetch:');
    });
  }

  // ===========================================================================
  // Callbacks
  // ===========================================================================

  Future<void> _callbackSection(ParityReport report) async {
    report.section('callbacks');

    await report.check('callbacks run per phase in order and compose', () async {
      final callbacks = DefaultEntityCallbacks([
        const _StampDisplayNameCallback(),
        const _AppendSuffixCallback(),
        const _NormalizeEmailAfterConvertCallback(),
      ]);

      final user = AppUser()..email = 'Mixed@Example.COM';
      final saved = callbacks.invokeBeforeSave(user, Object());
      expectEquals(saved.displayName, 'stamped-suffix', 'beforeSave composition:');

      final converted = callbacks.invokeAfterConvert(AppUser()..email = 'Mixed@Example.COM');
      expectEquals(converted.email, 'mixed@example.com', 'afterConvert:');
    });

    await report.check('callbacks only support their entity type', () async {
      final callbacks = DefaultEntityCallbacks([const _StampDisplayNameCallback()]);
      final profile = callbacks.invokeBeforeSave(AppProfile()..bio = 'x', Object());
      expectEquals(profile.bio, 'x', 'unsupported entity must pass through unchanged:');
    });

    await report.check('afterSave and afterLoad phases run', () async {
      final callbacks = DefaultEntityCallbacks([const _TrackAfterSaveCallback()]);
      final user = AppUser();
      final saved = callbacks.invokeAfterSave(user, Object());
      expectEquals(saved.scratch, 'after-save', 'afterSave:');
    });
  }

  // ===========================================================================
  // Domain events
  // ===========================================================================

  Future<void> _domainEventSection(ParityReport report) async {
    report.section('domain-events');

    await report.check('@DomainEvents publishes and @AfterDomainEventPublication clears', () async {
      final bus = _RecordingEventBus();
      final publisher = DefaultDomainEventsPublisher(bus);
      final ticket = SupportTicket()..open('printer on fire');
      expectEquals(ticket.pendingEvents().length, 1, 'pending before:');

      await publisher.publish(ticket);

      expectEquals(bus.events.length, 1, 'published events: ${bus.events}');
      expectTrue(bus.events.single is TicketOpenedEvent, 'event type: ${bus.events.single.runtimeType}');
      expectEquals((bus.events.single as TicketOpenedEvent).subject, 'printer on fire', 'subject:');
      expectTrue(ticket.pendingEvents().isEmpty, 'pending after:');
    });

    await report.check('publication failure still runs the after hook', () async {
      final bus = _FailingEventBus();
      final publisher = DefaultDomainEventsPublisher(bus);
      final ticket = SupportTicket()..open('boom');
      await expectThrows<StateError>(() => publisher.publish(ticket), 'publish:');
      expectTrue(ticket.pendingEvents().isEmpty, 'pending after failure:');
    });

    await report.check('a non-event result is rejected', () async {
      final bus = _RecordingEventBus();
      final publisher = DefaultDomainEventsPublisher(
        bus,
        metadataResolver: (aggregate) => DomainEventsMetadata(
          events: [DomainEventMethod('bad', (aggregate) => 'not an event')],
        ),
      );
      await expectThrows<IllegalArgumentException>(() => publisher.publish(Object()), 'bad result:');
    });
  }

  // ===========================================================================
  // Configuration / DataConfigurer
  // ===========================================================================

  Future<void> _configurationSection(ParityReport report) async {
    report.section('configuration');

    await report.check('DataConfigurer registers dialects and converters', () async {
      final configurer = _ParityConfigurer();
      final dialects = DefaultDialectRegistry();
      configurer.configureDialects(dialects);
      expectEquals(configurer.dialectCalls, 1, 'dialect hook calls:');
      expectNotNull(dialects.getDialect('mongodb'), 'registered mongodb dialect:');

      final converters = DefaultTypeConverterRegistry();
      configurer.configureTypeConverters(converters);
      expectEquals(configurer.converterCalls, 1, 'converter hook calls:');
      expectTrue(converters.getConverters().isNotEmpty, 'default converters are present:');
    });

    await report.check('MongoDialect is registered by the Mongo package contributor', () async {
      final registry = DefaultDialectRegistry.defaults(
        contributors: [const MongoDialectContributor()],
      );
      expectNotNull(registry.getDialect('mongodb'), 'mongodb dialect:');
      expectTrue(registry.getNames().contains('mongodb'), 'names: ${registry.getNames()}');
    });
  }

  // ===========================================================================
  // Migration / schema sync
  // ===========================================================================

  Future<void> _migrationSection(ParityReport report) async {
    report.section('migration');

    await report.check('document migration history repository records applied migrations', () async {
      final client = RecordingDocumentClient();
      final history = DocumentMigrationHistoryRepository(
        client: client,
        collectionName: 'parity_migration_history',
      );
      await history.ensureInitialized();
      expectTrue(await history.exists(), 'history collection:');

      await history.recordApplied(const AppliedMigration(
        version: '1',
        description: 'create users',
        checksum: 'abc',
        success: true,
      ));

      final rows = await history.findAll();
      expectEquals(rows.length, 1, 'rows:');
      expectEquals(rows.single.getVersion(), '1', 'version:');
      expectEquals(rows.single.getChecksum(), 'abc', 'checksum:');
      expectTrue(client.recorder.ofKind('insert').isNotEmpty, 'insert recorded:');
    });

    await report.check('schema synchronization is a documented no-op for document dialects', () async {
      // The SQL schema synchronizer is SQL-only. A document dialect has no
      // relational DDL to synchronize; collection creation is rendered by
      // MongoDialect.buildCreateTableQuery, covered in mongo-dialect.
      expectTrue(!const MongoDialect().isRelational(), 'Mongo dialect must not be relational');
    });

    await report.check('migration initializer ran at startup on the document client', () async {
      // The startup migration pass uses the document history repository; the
      // app booted without a SQL statement, which is the parity claim.
      expectTrue(
        _startupOperations.any(
          (operation) => operation.kind == 'find' && operation.collection == 'jetleaf_schema_migrations',
        ),
        'expected the migration history collection to be read at startup: '
        '${_startupOperations.map((operation) => operation.kind).toSet()}',
      );
    });

    report.skip(
      'SQL migration script generation',
      'DefaultMigrationScriptWriter requires a SqlDialect; document DDL is rendered '
      'by MongoDialect.buildCreateTableQuery/buildCreateIndexQuery instead (covered in mongo-dialect)',
    );
  }

  // ===========================================================================
  // Client contract
  // ===========================================================================

  Future<void> _clientContractSection(ParityReport report) async {
    report.section('document-client');

    await report.check('repository flows never issued SQL', () async {
      final sql = _client.recorder.operations.where((operation) => operation.kind.startsWith('sql')).toList();
      expectTrue(sql.isEmpty, 'unexpected SQL: $sql');
      expectTrue(_client.recorder.violations.isEmpty, 'client violations: ${_client.recorder.violations}');
    });

    await report.check('rendered filters are BSON documents, not SQL strings', () async {
      for (final operation in _client.recorder.operations) {
        final filter = operation.filter;
        if (filter == null) continue;
        for (final key in filter.keys) {
          expectTrue(
            !key.contains(' ') && !key.toUpperCase().contains('SELECT '),
            'field "$key" looks like SQL',
          );
        }
      }
    });

    await report.check('the recorder rejects malformed filter documents', () async {
      final client = RecordingDocumentClient();
      await expectThrows<StateError>(
        () => client.findDocuments('x', {r'$bogus': 1}),
        'unknown top-level operator:',
      );
      await expectThrows<StateError>(
        () => client.findDocuments('x', {
          'age': {r'$wat': 1},
        }),
        'unknown field operator:',
      );
      expectTrue(client.recorder.violations.isNotEmpty, 'violations recorded:');
    });

    await report.check('the recorder rejects malformed update documents', () async {
      final client = RecordingDocumentClient();
      await expectThrows<StateError>(
        () => client.updateDocuments('x', {}, {'name': 'no operator'}),
        'missing operator:',
      );
    });

    await report.check('in-memory matching supports operators, arrays and dotted paths', () async {
      final client = RecordingDocumentClient();
      client.seed('things', [
        {
          '_id': '1',
          'age': 20,
          'tags': ['a', 'b'],
          'address': {'city': 'Berlin'},
        },
        {
          '_id': '2',
          'age': 40,
          'tags': ['c'],
          'address': {'city': 'Paris'},
        },
      ]);

      expectEquals((await client.findDocuments('things', {
        'age': {r'$gte': 30},
      })).length, 1, 'gte:');
      expectEquals((await client.findDocuments('things', {
        'tags': 'a',
      })).length, 1, 'array equality:');
      expectEquals((await client.findDocuments('things', {
        'address.city': 'Paris',
      })).length, 1, 'dotted path:');
      expectEquals((await client.findDocuments('things', {
        'age': {r'$in': [20, 99]},
      })).length, 1, r'$in:');
      expectEquals((await client.findDocuments('things', {
        r'$or': [
          {'age': 20},
          {'age': 40},
        ],
      })).length, 2, r'$or:');
    });
  }
}

// =============================================================================
// Test doubles and callbacks
// =============================================================================

final class _RecordingEventBus extends ApplicationEventBus {
  final List<ApplicationEvent> events = [];

  @override
  Future<void> onEvent(ApplicationEvent event) async => events.add(event);
}

final class _FailingEventBus extends ApplicationEventBus {
  @override
  Future<void> onEvent(ApplicationEvent event) async => throw StateError('event bus down');
}

final class _StampDisplayNameCallback extends AbstractEntityCallback<AppUser>
    implements BeforeSaveCallback<AppUser> {
  const _StampDisplayNameCallback();

  @override
  AppUser onBeforeSave(AppUser entity, Object aggregateChange) => entity..displayName = 'stamped';

  @override
  int getOrder() => 10;
}

final class _AppendSuffixCallback extends AbstractEntityCallback<AppUser>
    implements BeforeSaveCallback<AppUser> {
  const _AppendSuffixCallback();

  @override
  AppUser onBeforeSave(AppUser entity, Object aggregateChange) =>
      entity..displayName = '${entity.displayName}-suffix';

  @override
  int getOrder() => 20;
}

final class _NormalizeEmailAfterConvertCallback extends AbstractEntityCallback<AppUser>
    implements AfterConvertCallback<AppUser> {
  const _NormalizeEmailAfterConvertCallback();

  @override
  AppUser onAfterConvert(AppUser entity) => entity..email = entity.email.toLowerCase();
}

final class _TrackAfterSaveCallback extends AbstractEntityCallback<AppUser>
    implements AfterSaveCallback<AppUser> {
  const _TrackAfterSaveCallback();

  @override
  AppUser onAfterSave(AppUser entity, Object aggregateChange) => entity..scratch = 'after-save';
}

final class _ParityConfigurer extends DataConfigurer {
  int dialectCalls = 0;
  int converterCalls = 0;

  @override
  void configureDialects(ConfigurableDialectRegistry registry) {
    dialectCalls++;
    registry.registerDialect(const MongoDialect());
  }

  @override
  void configureTypeConverters(TypeConverterRegistry registry) {
    converterCalls++;
    registry.register(const UpperCaseConverter());
  }
}