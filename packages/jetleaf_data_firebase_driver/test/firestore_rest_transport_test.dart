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

import 'package:firebase_admin_sdk/firebase_admin_sdk.dart';
import 'package:firebase_admin_sdk/firestore.dart';
import 'package:google_cloud_firestore/google_cloud_firestore.dart'
    show FirestoreClientErrorCode, FirestoreException;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:jetleaf_data_firebase_driver/firestore.dart';
import 'package:jetleaf_data_firebase_driver/jetleaf_data_firebase_driver.dart'
    show FirebaseExceptionTranslator;
import 'package:jetleaf_data_firebase_driver/src/firestore/firestore_admin_executor.dart';
import 'package:test/test.dart';

void main() {
  group('FirestoreRestTransport reads', () {
    test('getDocument injects _id and returns null when missing', () async {
      final executor = _FakeExecutor()
        ..store['users/ada'] = {'name': 'Ada', 'age': 36};
      final transport = _transport(executor);

      expect(await transport.getDocument('users', 'ada'), {
        'name': 'Ada',
        'age': 36,
        '_id': 'ada',
      });
      expect(await transport.getDocument('users', 'missing'), isNull);
    });

    test('queryDocuments forwards filter, ordering and bounds', () async {
      final executor = _FakeExecutor()
        ..queryResult = [FirestoreDocument('ada', {'name': 'Ada'})];
      final transport = _transport(executor);

      final documents = await transport.queryDocuments(
        FirestoreQuery(
          'users',
          filter: {
            'age': {'\$gte': 18},
            'active': true,
          },
          orderBy: [FirestoreOrder('age', descending: true)],
          limit: 5,
          offset: 2,
        ),
      );

      expect(documents, [
        {'name': 'Ada', '_id': 'ada'},
      ]);
      final spec = executor.queries.single;
      expect(spec.collectionPath, 'users');
      expect(spec.limit, 5);
      expect(spec.offset, 2);
      expect(spec.orderBy.single.field, 'age');
      expect(spec.orderBy.single.descending, isTrue);

      final composite = spec.filter! as FirestoreCompositeCondition;
      expect(composite.conjunction, isTrue);
      expect(composite.children, hasLength(2));
      final age = composite.children[0] as FirestoreFieldCondition;
      expect(age.field, 'age');
      expect(age.operator, FirestoreFilterOperator.greaterThanOrEqual);
      expect(age.value, 18);
      final active = composite.children[1] as FirestoreFieldCondition;
      expect(active.operator, FirestoreFilterOperator.equal);
      expect(active.value, isTrue);
    });

    test('queryDocuments supports \$or, \$in and null checks', () async {
      final executor = _FakeExecutor();
      final transport = _transport(executor);

      await transport.queryDocuments(
        FirestoreQuery(
          'users',
          filter: {
            '\$or': [
              {
                'role': {
                  '\$in': ['admin', 'owner'],
                },
              },
              {
                'deletedAt': {'\$ne': null},
              },
            ],
          },
        ),
      );

      final root = executor.queries.single.filter! as FirestoreCompositeCondition;
      expect(root.conjunction, isFalse);
      final role = root.children[0] as FirestoreFieldCondition;
      expect(role.operator, FirestoreFilterOperator.isIn);
      expect(role.value, ['admin', 'owner']);
      final deleted = root.children[1] as FirestoreFieldCondition;
      expect(deleted.operator, FirestoreFilterOperator.isNotNull);
    });

    test('queryDocuments rejects unsupported operators', () {
      final transport = _transport(_FakeExecutor());

      expect(
        () => transport.queryDocuments(
          FirestoreQuery(
            'users',
            filter: {
              'name': {'\$regex': '^A'},
            },
          ),
        ),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('countDocuments uses a count spec without bounds', () async {
      final executor = _FakeExecutor()..countResult = 3;
      final transport = _transport(executor);

      final count = await transport.countDocuments('users', {'active': true});

      expect(count, 3);
      final spec = executor.queries.single;
      expect(spec.collectionPath, 'users');
      expect(spec.limit, isNull);
      expect(spec.offset, isNull);
      expect(spec.filter, isA<FirestoreFieldCondition>());
    });
  });

  group('FirestoreRestTransport writes', () {
    test('insertDocument uses the supplied id and returns _id', () async {
      final executor = _FakeExecutor();
      final transport = _transport(executor);

      final stored = await transport.insertDocument('users', {
        'name': 'Ada',
      }, documentId: 'ada');

      expect(stored, {'name': 'Ada', '_id': 'ada'});
      expect(executor.store['users/ada'], {'name': 'Ada'});
    });

    test('insertDocument reuses an explicit _id field', () async {
      final executor = _FakeExecutor();
      final transport = _transport(executor);

      await transport.insertDocument('users', {'_id': 'ada', 'name': 'Ada'});

      expect(executor.store.containsKey('users/ada'), isTrue);
    });

    test('setDocument merges only when requested', () async {
      final executor = _FakeExecutor()..store['users/ada'] = {'name': 'Ada'};
      final transport = _transport(executor);

      await transport.setDocument('users', 'ada', {'age': 36}, merge: true);
      expect(executor.store['users/ada'], {'name': 'Ada', 'age': 36});

      await transport.setDocument('users', 'ada', {'city': 'London'});
      expect(executor.store['users/ada'], {'city': 'London'});
    });

    test('updateDocument applies \$set, \$unset and \$inc', () async {
      final executor = _FakeExecutor()
        ..store['users/ada'] = {'name': 'Ada', 'visits': 1, 'old': true};
      final transport = _transport(executor);

      await transport.updateDocument('users', 'ada', {
        'name': 'Ada Lovelace',
        '\$inc': {'visits': 2},
        '\$unset': ['old'],
      });

      expect(executor.store['users/ada'], {
        'name': 'Ada Lovelace',
        'visits': 3,
      });
    });

    test('updateDocument rejects unknown operators', () {
      final transport = _transport(_FakeExecutor());

      expect(
        () => transport.updateDocument('users', 'ada', {
          '\$rename': {'a': 'b'},
        }),
        throwsA(isA<UnsupportedOperationException>()),
      );
    });

    test('updateDocuments queries, then commits one write per document', () async {
      final executor = _FakeExecutor()
        ..queryResult = [
          FirestoreDocument('ada', {}),
          FirestoreDocument('bob', {}),
        ];
      final transport = _transport(executor);

      final updated = await transport.updateDocuments(
        'users',
        {'active': true},
        {'active': false},
        limit: 10,
      );

      expect(updated, 2);
      expect(executor.queries.single.limit, 10);
      expect(executor.commits, hasLength(2));
      final write = executor.commits.first as FirestoreUpdateWrite;
      expect(write.path, 'users/ada');
      expect((write.updates.single as FirestoreSetField).value, isFalse);
    });

    test('deleteDocuments queries, then commits deletes', () async {
      final executor = _FakeExecutor()
        ..queryResult = [FirestoreDocument('ada', {})];
      final transport = _transport(executor);

      final deleted = await transport.deleteDocuments('users', {});

      expect(deleted, 1);
      expect((executor.commits.single as FirestoreDeleteWrite).path, 'users/ada');
    });

    test('a create conflict is translated to DuplicateKeyException', () {
      final executor = _FakeExecutor()
        ..failure = FirestoreException(
          FirestoreClientErrorCode.alreadyExists,
          'already exists',
        );
      final transport = _transport(executor);

      expect(
        () => transport.insertDocument('users', {}, documentId: 'ada'),
        throwsA(isA<DuplicateKeyException>()),
      );
    });

    test('a missing read is translated to EntityNotFoundException', () {
      final executor = _FakeExecutor()
        ..failure = FirestoreException(
          FirestoreClientErrorCode.notFound,
          'missing',
        );
      final transport = _transport(executor);

      expect(
        () => transport.getDocument('users', 'missing'),
        throwsA(isA<EntityNotFoundException>()),
      );
    });
  });

  group('FirestoreRestTransport transactions', () {
    test('reads and writes go through the session, then commit', () async {
      final executor = _FakeExecutor();
      final transport = _transport(executor);

      final transaction = await transport.beginTransaction();
      expect(transaction, isA<FirestoreTransaction>());
      final session = executor.lastSession!;

      await transaction.getDocument('users', 'ada');
      await transaction.setDocument('users', 'ada', {'name': 'Ada Lovelace'});
      await transaction.updateDocument('users', 'ada', {
        '\$inc': {'visits': 1},
      });
      await transaction.deleteDocument('users', 'old');
      await transaction.commit();

      expect(session.calls, [
        'get:users/ada',
        'set:users/ada',
        'update:users/ada',
        'delete:users/old',
      ]);
      expect(session.committed, 1);
    });

    test('updateDocuments reads in the session and buffers updates', () async {
      final executor = _FakeExecutor();
      final transport = _transport(executor);
      final transaction = await transport.beginTransaction();
      final session = executor.lastSession!
        ..queryResult = [FirestoreDocument('ada', {})];

      final updated = await transaction.updateDocuments(
        'users',
        {'active': true},
        {'active': false},
      );

      expect(updated, 1);
      expect(session.calls, contains('query:users'));
      expect(session.calls, contains('update:users/ada'));
    });

    test('a finished transaction rejects further operations', () async {
      final transport = _transport(_FakeExecutor());
      final transaction = await transport.beginTransaction();

      await transaction.rollback();

      expect(
        () => transaction.getDocument('users', 'ada'),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });

  group('FirestoreRestTransport lifecycle', () {
    test('rejects operations after close', () async {
      final executor = _FakeExecutor();
      final transport = _transport(executor);

      await transport.close();

      expect(executor.closed, isTrue);
      expect(
        () => transport.getDocument('users', 'ada'),
        throwsA(isA<IllegalStateException>()),
      );
    });

    test('newDocumentId is non-empty and unique', () {
      final transport = _transport(_FakeExecutor());
      final ids = {for (var i = 0; i < 100; i++) transport.newDocumentId()};

      expect(ids, hasLength(100));
      expect(ids.every((id) => id.isNotEmpty && !id.contains('/')), isTrue);
    });

    test('rejects a configuration without a project id', () {
      expect(
        () => FirestoreRestTransport(config: const FirebaseConfig()),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects ownsClient without a client', () {
      expect(
        () => FirestoreRestTransport(
          config: const FirebaseConfig(projectId: 'demo'),
          ownsClient: true,
        ),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects a document id containing a slash', () {
      final transport = _transport(_FakeExecutor());

      expect(
        () => transport.getDocument('users', 'a/b'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('FirestoreAdminTransport is an alias of the same type', () {
      final FirestoreAdminTransport transport = _transport(_FakeExecutor());

      expect(transport, isA<FirestoreRestTransport>());
    });
  });

  group('Firestore settings', () {
    test('carry project, database and the emulator override', () {
      final settings = FirestoreRestTransport.buildSettings(
        const FirebaseConfig(
          projectId: 'demo',
          firestoreEmulatorHost: 'localhost:8080',
        ),
        'analytics',
      );

      expect(settings.projectId, 'demo');
      expect(settings.databaseId, 'analytics');
      expect(settings.environmentOverride, {
        'FIRESTORE_EMULATOR_HOST': 'localhost:8080',
      });
    });

    test('omit the emitter override without an emulator', () {
      final settings = FirestoreRestTransport.buildSettings(
        const FirebaseConfig(projectId: 'demo'),
        '(default)',
      );

      expect(settings.environmentOverride, isNull);
    });

    test('the admin SDK derives them from the app credential', () async {
      final app = FirebaseApp.initializeApp(
        name: 'jetleaf-settings-test-${DateTime.now().microsecondsSinceEpoch}',
        options: AppOptions(
          projectId: 'demo',
          credential: Credential.fromApplicationDefaultCredentials(),
        ),
      );
      try {
        // Firestore.internal is the only entry point to the service object;
        // buildSettingsForTesting and initializeDatabase are its public
        // testing seams.
        // ignore: invalid_use_of_internal_member
        final service = Firestore.internal(app);
        final settings = service.buildSettingsForTesting('analytics', null);

        expect(settings.projectId, 'demo');
        expect(settings.databaseId, 'analytics');

        // ignore: invalid_use_of_internal_member
        final database = service.initializeDatabase('analytics', settings);
        expect(
          // ignore: invalid_use_of_internal_member
          identical(service.initializeDatabase('analytics', settings), database),
          isTrue,
        );
      } finally {
        await FirebaseApp.deleteApp(app);
      }
    });
  });

  group('FirebaseExceptionTranslator', () {
    const translator = FirebaseExceptionTranslator();

    test('maps Firestore error codes to the Jetleaf hierarchy', () {
      expect(
        translator.translate(
          FirestoreException(FirestoreClientErrorCode.notFound, 'missing'),
        ),
        isA<EntityNotFoundException>(),
      );
      expect(
        translator.translate(
          FirestoreException(FirestoreClientErrorCode.alreadyExists, 'exists'),
        ),
        isA<DuplicateKeyException>(),
      );
      expect(
        translator.translate(
          FirestoreException(
            FirestoreClientErrorCode.failedPrecondition,
            'precondition',
          ),
        ),
        isA<OptimisticLockException>(),
      );
      expect(
        translator.translate(
          FirestoreException(FirestoreClientErrorCode.unavailable, 'down'),
        ),
        isA<DataAccessResourceFailureException>(),
      );
    });

    test('maps Admin SDK network failures', () {
      expect(
        translator.translate(FirebaseAppException(AppErrorCode.networkError)),
        isA<DataAccessResourceFailureException>(),
      );
      expect(
        translator.translate(FirebaseAppException(AppErrorCode.networkTimeout)),
        isA<QueryTimeoutException>(),
      );
    });
  });
}

/// Builds a transport over [executor] so no network or credentials are used.
FirestoreRestTransport _transport(FirestoreExecutor executor) =>
    FirestoreRestTransport.withExecutor(
      config: const FirebaseConfig(projectId: 'demo'),
      executor: executor,
    );

/// In-memory [FirestoreExecutor] that records the specs and writes it receives.
final class _FakeExecutor implements FirestoreExecutor {
  final Map<String, Map<String, Object?>> store = {};
  final List<FirestoreQuerySpec> queries = [];
  final List<FirestoreWrite> commits = [];
  List<FirestoreDocument> queryResult = const [];
  int countResult = 0;
  Object? failure;
  bool closed = false;
  _FakeSession? nextSession;
  _FakeSession? lastSession;

  void _check() {
    if (failure != null) throw failure!;
  }

  @override
  Future<FirestoreDocument?> getDocument(String path) async {
    _check();
    final data = store[path];
    return data == null
        ? null
        : FirestoreDocument(_idOf(path), Map<String, Object?>.of(data));
  }

  @override
  Future<FirestoreDocument> createDocument(
    String path,
    Map<String, Object?> data,
  ) async {
    _check();
    store[path] = Map<String, Object?>.of(data);
    return FirestoreDocument(_idOf(path), Map<String, Object?>.of(data));
  }

  @override
  Future<void> setDocument(
    String path,
    Map<String, Object?> data, {
    required bool merge,
  }) async {
    _check();
    if (merge) {
      store.putIfAbsent(path, () => {}).addAll(data);
    } else {
      store[path] = Map<String, Object?>.of(data);
    }
  }

  @override
  Future<void> updateDocument(
    String path,
    List<FirestoreFieldUpdate> updates,
  ) async {
    _check();
    final target = store.putIfAbsent(path, () => {});
    for (final update in updates) {
      switch (update) {
        case FirestoreSetField(:final field, :final value):
          target[field] = value;
        case FirestoreUnsetField(:final field):
          target.remove(field);
        case FirestoreIncrementField(:final field, :final delta):
          target[field] = ((target[field] as num?) ?? 0) + delta;
      }
    }
  }

  @override
  Future<void> deleteDocument(String path) async {
    _check();
    store.remove(path);
  }

  @override
  Future<List<FirestoreDocument>> query(FirestoreQuerySpec spec) async {
    _check();
    queries.add(spec);
    return queryResult;
  }

  @override
  Future<int> count(FirestoreQuerySpec spec) async {
    _check();
    queries.add(spec);
    return countResult;
  }

  @override
  Future<void> commit(List<FirestoreWrite> writes) async {
    _check();
    commits.addAll(writes);
  }

  @override
  Future<FirestoreExecutorSession> beginTransaction() async {
    _check();
    return lastSession = nextSession ??= _FakeSession();
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

/// In-memory transaction session that records the calls it receives.
final class _FakeSession implements FirestoreExecutorSession {
  final List<String> calls = [];
  final List<FirestoreWrite> writes = [];
  List<FirestoreDocument> queryResult = const [];
  int countResult = 0;
  int committed = 0;
  int rolledBack = 0;
  Object? failure;

  void _check() {
    if (failure != null) throw failure!;
  }

  @override
  Future<FirestoreDocument?> getDocument(String path) async {
    _check();
    calls.add('get:$path');
    return null;
  }

  @override
  Future<List<FirestoreDocument>> query(FirestoreQuerySpec spec) async {
    _check();
    calls.add('query:${spec.collectionPath}');
    return queryResult;
  }

  @override
  Future<int> count(FirestoreQuerySpec spec) async {
    _check();
    calls.add('count:${spec.collectionPath}');
    return countResult;
  }

  @override
  void setDocument(
    String path,
    Map<String, Object?> data, {
    required bool merge,
  }) {
    calls.add('set:$path');
    writes.add(FirestoreUpdateWrite(path, [
      for (final entry in data.entries) FirestoreSetField(entry.key, entry.value),
    ]));
  }

  @override
  void updateDocument(String path, List<FirestoreFieldUpdate> updates) {
    calls.add('update:$path');
    writes.add(FirestoreUpdateWrite(path, updates));
  }

  @override
  void deleteDocument(String path) {
    calls.add('delete:$path');
    writes.add(FirestoreDeleteWrite(path));
  }

  @override
  Future<void> commit() async {
    _check();
    committed++;
  }

  @override
  Future<void> rollback() async {
    _check();
    rolledBack++;
  }
}

/// Returns the last segment of a document path.
String _idOf(String path) => path.split('/').last;
