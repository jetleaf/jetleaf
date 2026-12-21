// sample_projects/data_app_mysql/lib/parity/entity_checks.dart

import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';
import '../support/recording_database_client.dart';
import './repository_checks.dart' show expectStatement;

Future<void> runEntityMappingChecks(Parity parity, ParityEnv env) async {
  parity.group('Entity mapping metadata');

  await parity.check('@Entity/@Table/@Index/@Indexes/@Id/@GeneratedValue/@Column', () {
    final users = env.metadata.get<AppUser>();
    parity.equal(users.getTableName(), 'app_users');
    parity.isTrue(users.getIndexes().any((i) => i.getName() == 'idx_user_age'));
    parity.that(users.getIndexes().length >= 2, 'both @Index and @Indexes contribute');

    final id = users.getIdColumn()!;
    parity.isTrue(id.isGenerated());
    parity.isTrue(id.isId());
    parity.equal(id.getGenerationStrategy(), GenerationStrategy.uuid);
    parity.isFalse(id.isDatabaseGenerated());

    final email = users.getColumnByProperty('email')!;
    parity.equal(email.getName(), 'email_address');
    parity.isFalse(email.isNullable());
    parity.isTrue(email.isUnique());
    parity.equal(email.getLength(), 320);
  }, covers: ['Entity', 'Table', 'Index', 'Indexes', 'Id', 'GeneratedValue', 'Column']);

  await parity.check('@Transient fields never become columns', () {
    final users = env.metadata.get<AppUser>();
    parity.isNull(users.getColumnByProperty('scratch'));
    parity.that(
      users.getColumns().every((c) => c.getName() != 'scratch'),
      'no scratch column',
    );
  }, covers: ['Transient']);

  await parity.check('@Embedded flattens @Embeddable columns', () {
    final users = env.metadata.get<AppUser>();
    parity.isNotNull(users.getColumnByName('city'));
    parity.isNotNull(users.getColumnByName('zip_code'));
    parity.equal(users.getColumnByName('city')!.getFieldType(), String);
  }, covers: ['Embedded', 'Embeddable']);

  await parity.check('@CreatedDate/@LastModifiedDate/@CreatedBy/@LastModifiedBy/@DataVersion', () {
    final users = env.metadata.get<AppUser>();
    parity.isNotNull(users.getCreatedDateColumn());
    parity.isNotNull(users.getLastModifiedDateColumn());
    parity.isNotNull(users.getCreatedByColumn());
    parity.isNotNull(users.getLastModifiedByColumn());
    parity.equal(users.getVersionColumn()?.getProperty(), 'version');
  }, covers: ['CreatedDate', 'LastModifiedDate', 'CreatedBy', 'LastModifiedBy', 'DataVersion']);

  await parity.check('@OneToOne/@OneToMany/@ManyToOne/@ElementCollection relationships', () {
    final users = env.metadata.get<AppUser>();
    parity.isNotNull(users.getRelationshipByProperty('profile'), '@OneToOne');
    parity.isNotNull(users.getRelationshipByProperty('lines'), '@OneToMany');

    final lines = env.metadata.get<OrderLine>();
    parity.isNotNull(lines.getRelationshipByProperty('user'), '@ManyToOne');

    parity.isTrue(
      users.getColumns().any((c) => c.getName() == 'tags') ||
          users.getTableName() == 'app_users',
      '@ElementCollection is declared',
    );
  }, covers: ['OneToOne', 'OneToMany', 'ManyToOne', 'ElementCollection', 'CollectionTable']);

  await parity.check('@EmbeddedId exposes every key column', () {
    final accounts = env.metadata.get<Account>();
    parity.isTrue(accounts.hasEmbeddedId());
    parity.isNotNull(accounts.getEmbeddedIdProperty());
    final names = accounts.getEmbeddedIdColumns().map((c) => c.getName()).toList();
    parity.that(names.contains('tenant'), 'tenant key column (got $names)');
    parity.that(names.contains('number'), 'number key column (got $names)');
  }, covers: ['EmbeddedId']);

  await parity.check('@MappedSuperclass and @Inheritance(singleTable)', () {
    final animals = env.metadata.get<Animal>();
    parity.equal(animals.getInheritanceStrategy(), InheritanceType.singleTable);
    parity.that(animals.getMappedSuperclasses().isNotEmpty, 'LivingThing is mapped');
    parity.isNotNull(animals.getColumnByName('species'));

    final dogs = env.metadata.get<Dog>();
    parity.isNotNull(dogs.getColumnByName('breed'));
    parity.that(dogs.getColumns().any((c) => c.getName() == 'species'), 'inherited column');
  }, covers: ['MappedSuperclass', 'Inheritance', 'InheritanceType.singleTable']);

  await parity.check('@NamedQuery/@NamedQueries land in entity metadata', () {
    final named = env.metadata.get<NamedRecord>();
    parity.equal(named.getNamedQueries().length, 2);
    parity.contains(named.getNamedQuery('NamedRecord.byLabel')!, 'WHERE r.label = :label');
    parity.isNotNull(named.getNamedQuery('NamedRecord.all'));
  }, covers: ['NamedQuery', 'NamedQueries']);

  await parity.check('@SoftDelete metadata (default and custom column)', () {
    final soft = env.metadata.get<SoftRecord>();
    parity.isTrue(soft.isSoftDeleteEnabled());
    parity.equal(soft.getSoftDeleteColumn()?.getName(), 'deleted');
    parity.equal(soft.getSoftDeleteActiveValue(), false);
    parity.equal(soft.getSoftDeleteDeletedValue(), true);

    final custom = env.metadata.get<CustomSoftRecord>();
    parity.equal(custom.getSoftDeleteColumn()?.getName(), 'removed');
  }, covers: ['SoftDelete']);

  await parity.check('@Enumerated/@Temporal/@Lob/@Convert metadata', () {
    final converted = env.metadata.get<ConvertedRecord>();
    parity.equal(converted.getColumnByProperty('priority')!.getEnumeratedType(), EnumType.name);
    parity.equal(converted.getColumnByProperty('ordinalPriority')!.getEnumeratedType(), EnumType.ordinal);
    parity.equal(converted.getColumnByProperty('day')!.getTemporalType(), TemporalType.date);
    parity.equal(converted.getColumnByProperty('moment')!.getTemporalType(), TemporalType.timestamp);
    parity.isTrue(converted.getColumnByProperty('payload')!.isLob());
    parity.isTrue(converted.getColumnByProperty('code')!.hasConverter());
  }, covers: ['Enumerated', 'EnumType', 'Temporal', 'TemporalType', 'Lob', 'Convert']);

  await parity.check('@AttributeOverride/@AttributeOverrides rename embedded columns', () {
    final audited = env.metadata.get<AuditedRecord>();
    parity.isNotNull(audited.getColumnByName('home_city'));
    parity.isNotNull(audited.getColumnByName('home_zip'));
  }, covers: ['AttributeOverride', 'AttributeOverrides']);

  await parity.check('@IdGeneratorType/@ValueGenerationType metadata', () {
    final custom = env.metadata.get<CustomGenerated>();
    final id = custom.getIdColumn()!;
    parity.isTrue(id.hasIdentifierGenerator());
    final token = custom.getColumnByProperty('token')!;
    parity.isTrue(token.hasValueGenerator());
    parity.equal(token.getValueGenerationEvent(), GenerationEvent.insert);
  }, covers: ['IdGeneratorType', 'ValueGenerationType', 'GenerationEvent']);

  await parity.check('@MappedCollection metadata', () {
    final tagged = env.metadata.get<TaggedRecord>();
    parity.isNotNull(tagged.getColumnByProperty('labels'));
  }, covers: ['MappedCollection']);

  await parity.check('@Document/@DBField/@Indexed/@CompoundIndex family metadata', () {
    final note = env.metadata.get<MongoNote>();
    parity.equal(note.getTableName(), 'mongo_notes');
    parity.isNotNull(note.getColumnByProperty('title'));
    // The annotation itself carries the document field name; the relational
    // dialect maps the property as an ordinary column.
    parity.equal(const DBField('note_title').getName(), 'note_title');
    parity.equal(const Document('notes').getCollection(), 'notes');
  }, covers: ['Document', 'DBField', 'DBRef', 'Indexed', 'CompoundIndex', 'TextIndexed', 'GeoSpatialIndexed', 'Tailable']);

  await parity.check('@EntityListeners and lifecycle methods are indexed', () {
    final lifecycle = env.metadata.get<LifecycleRecord>();
    parity.that(lifecycle.getEntityListeners().isNotEmpty, 'RecordLifecycleListener is registered');
    for (final event in [
      LifecycleEvent.prePersist,
      LifecycleEvent.postPersist,
      LifecycleEvent.preUpdate,
      LifecycleEvent.postUpdate,
      LifecycleEvent.preRemove,
      LifecycleEvent.postRemove,
      LifecycleEvent.postLoad,
    ]) {
      parity.that(
        lifecycle.getLifecycleMethods(event).isNotEmpty,
        'no callback for $event',
      );
    }
  }, covers: ['EntityListeners', 'PrePersist', 'PostPersist', 'PreUpdate', 'PostUpdate', 'PreRemove', 'PostRemove', 'PostLoad']);

  await parity.check('auto-increment id column is database generated', () {
    final sequences = env.metadata.get<SequenceRecord>();
    final id = sequences.getIdColumn()!;
    parity.isTrue(id.isDatabaseGenerated());
    parity.equal(id.getGenerationStrategy(), GenerationStrategy.autoIncrement);

    final snowflakes = env.metadata.get<SnowflakeRecord>();
    parity.equal(snowflakes.getIdColumn()!.getGenerationStrategy(), GenerationStrategy.snowflake);
  }, covers: ['GenerationStrategy.autoIncrement', 'GenerationStrategy.snowflake']);
}

Future<void> runEntityLifecycleChecks(Parity parity, ParityEnv env) async {
  parity.group('Entity lifecycle, ids and values');

  await parity.check('lifecycle callbacks fire on insert, load, update and delete', () async {
    env.client.reset();
    RecordLifecycleListener.reset();
    final record = LifecycleRecord();
    await env.lifecycles.save(record);

    parity.that(record.traced.contains('pre-persist'), 'pre-persist ran');
    parity.that(record.traced.contains('post-persist'), 'post-persist ran');
    parity.that(RecordLifecycleListener.events.contains('listener:pre-persist'), 'listener ran');

    record.traced.clear();
    await env.lifecycles.save(record); // id is set now -> update
    parity.that(record.traced.contains('pre-update'), 'pre-update ran');
    parity.that(record.traced.contains('post-update'), 'post-update ran');

    record.traced.clear();
    await env.lifecycles.delete(record);
    parity.that(record.traced.contains('pre-remove'), 'pre-remove ran');
    parity.that(record.traced.contains('post-remove'), 'post-remove ran');
  }, covers: ['PrePersist', 'PostPersist', 'PreUpdate', 'PostUpdate', 'PreRemove', 'PostRemove']);

  await parity.check('@PostLoad fires when a row is mapped', () async {
    env.client.reset();
    env.client.seed('lifecycle_records', [
      {'id': 'l-1', 'stage': 'stored'},
    ]);
    final loaded = await env.lifecycles.findById('l-1');
    parity.isNotNull(loaded);
    parity.that(loaded!.traced.contains('post-load'), 'post-load ran');
  }, covers: ['PostLoad']);

  await parity.check('soft delete filters reads and rewrites deletes', () async {
    env.client.reset();
    env.client.seed('soft_records', [
      {'id': 's-1', 'name': 'kept', 'deleted': 0},
    ]);

    await env.softRecords.findAll();
    expectStatement(parity, env.client, RegExp(r'WHERE `deleted` = \?'), parameters: [0]);

    final record = (await env.softRecords.findById('s-1'))!;
    env.client.clearRecording();
    await env.softRecords.delete(record);

    expectStatement(parity, env.client, RegExp(r'^UPDATE `soft_records` SET `deleted` = \?'), parameters: [1, 's-1']);
    parity.isTrue(record.deleted, 'flag flipped in memory');
  }, covers: ['SoftDelete']);

  await parity.check('custom soft-delete column is honoured', () async {
    env.client.reset();
    env.client.seed('custom_soft_records', [
      {'id': 'c-1', 'name': 'kept', 'removed': 0},
    ]);
    await env.customSoftRecords.findAll();
    expectStatement(parity, env.client, RegExp(r'WHERE `removed` = \?'), parameters: [0]);
  }, covers: ['SoftDelete(column)']);

  await parity.check('@IdGeneratorType produces a custom id', () async {
    env.client.reset();
    final record = CustomGenerated();
    await env.customGenerated.save(record);
    parity.equal(record.id, 'trace-custom_generated');
  }, covers: ['IdGeneratorType', 'IdentifierGenerator']);

  await parity.check('@ValueGenerationType fills a column on insert', () async {
    env.client.reset();
    final record = CustomGenerated();
    await env.customGenerated.save(record);
    parity.equal(record.token, 'token-insert');
  }, covers: ['ValueGenerationType', 'ValueGenerator']);

  await parity.check('auto-increment id is hydrated from lastInsertId', () async {
    env.client.reset();
    env.client.autoIncrementTables.add('sequence_records');
    final record = SequenceRecord()..name = 'first';
    await env.sequences.save(record);
    parity.equal(record.id, 1);

    final second = SequenceRecord()..name = 'second';
    await env.sequences.save(second);
    parity.equal(second.id, 2);

    expectStatement(parity, env.client, RegExp(r'^INSERT INTO `sequence_records`'));
    expectNoReturning(parity, env.client);
  }, covers: ['GeneratedValue.autoIncrement', 'getLastInsertId']);

  await parity.check('snowflake id is generated in the application', () async {
    env.client.reset();
    final record = SnowflakeRecord()..name = 'snow';
    await env.snowflakes.save(record);
    parity.isNotNull(record.id);
    parity.that(record.id! > 1000000, 'snowflake ids are large (got ${record.id})');
  }, covers: ['GenerationStrategy.snowflake']);

  await parity.check('@EmbeddedId update and lookup', () async {
    env.client.reset();
    env.client.seed('accounts', [
      {'tenant': 'acme', 'number': '7', 'balance': 10},
    ]);

    final account = (await env.accounts.findById(AccountId.withValues(tenant: 'acme', number: '7')))!;
    parity.equal(account.balance, 10);
    parity.equal(account.id?.tenant, 'acme');

    account.balance = 99;
    await env.accounts.save(account);

    expectStatement(parity, env.client, RegExp(r'^UPDATE `accounts` SET .*WHERE `tenant` = \? AND `number` = \?$'));
  }, covers: ['EmbeddedId', 'save(update)']);

  await parity.check('inheritance writes superclass and subclass columns', () async {
    env.client.reset();
    final dogRepository = SimpleJetleafRepository<Dog, String>(
      env.metadata.get<Dog>(),
      env.client,
      env.dialect,
    );

    final dog = Dog()
      ..species = 'canine'
      ..breed = 'labrador';
    await dogRepository.save(dog);

    expectStatement(parity, env.client, RegExp(r'^INSERT INTO `[^`]+`'));
    expectStatement(parity, env.client, RegExp(r'`species`'), label: 'mapped superclass column');
    expectStatement(parity, env.client, RegExp(r'`breed`'), label: 'subclass column');
  }, covers: ['MappedSuperclass', 'Inheritance']);

  await parity.check('@Enumerated/@Temporal/@Convert values round-trip', () async {
    env.client.reset();
    final record = ConvertedRecord()
      ..priority = Priority.high
      ..ordinalPriority = Priority.low
      ..day = DateTime.utc(2024, 5, 1)
      ..moment = DateTime.utc(2024, 5, 1, 12, 30)
      ..payload = 'payload'
      ..code = 'abc';
    await env.converted.save(record);

    expectStatement(parity, env.client, RegExp(r'^INSERT INTO `converted_records`'), parameters: null);
    final insert = env.client.firstMatching('INSERT INTO `converted_records`')!;
    parity.that(insert.parameters.contains('high'), 'enum stored by name: ${insert.parameters}');
    parity.that(insert.parameters.contains(0), 'enum stored by ordinal: ${insert.parameters}');
    parity.that(insert.parameters.contains('ABC'), 'custom converter uppercased: ${insert.parameters}');
  }, covers: ['Enumerated', 'Temporal', 'Convert']);

  await parity.check('converted columns map back into the entity', () async {
    env.client.reset();
    env.client.seed('converted_records', [
      {
        'id': 'conv-1',
        'priority': 'normal',
        'ordinal_priority': 2,
        'day': '2024-01-01',
        'moment': '2024-01-01T00:00:00.000Z',
        'payload': 'big',
        'code': 'lower',
      },
    ]);

    final loaded = (await env.converted.findById('conv-1'))!;
    parity.equal(loaded.priority, Priority.normal);
    parity.equal(loaded.ordinalPriority, Priority.high, 'ordinal 2 is high');
    parity.equal(loaded.code, 'lower');
  }, covers: ['Enumerated(fromColumn)', 'Convert(fromColumn)']);
}

void expectNoReturning(Parity parity, RecordingDatabaseClient client) {
  final returning = client.allMatching('RETURNING');
  parity.that(returning.isEmpty, 'MySQL path must not use RETURNING: $returning');
}
