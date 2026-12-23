// test/repository/proxyable/dynamic_projection_test.dart

import 'package:test/test.dart';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';

import '../../support/ensure_registry.dart';
import '../../support/fake_database_client.dart';
import '../../support/test_entities.dart';

/// Concrete DTO used as a runtime projection.
class ProjectedUser {
  final String? email;
  final int? age;

  const ProjectedUser({this.email, this.age});
}

/// Interface the entity does not implement, used to prove interface
/// projections are rejected at runtime.
abstract interface class UnimplementedView {
  String? get email;
}

/// Repository contract exercising dynamic projection parameter shapes.
abstract interface class ProjectionRepository {
  Future<List<ProjectedUser>> findByActiveTrue(Class<ProjectedUser> projection);

  Future<List<ProjectedUser>> findByActiveTrueType(Type projection);

  Future<ProjectedUser?> findByEmail(String email, Class<ProjectedUser> projection);

  Future<List<ProjectedUser>> withoutProjection(String email);

  Future<List<ProjectedUser>> ambiguous(
    Class<ProjectedUser> first,
    Class<ProjectedUser> second,
  );
}

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadata<TestUser> metadata;
  late Method activeMethod;
  late Method typeMethod;
  late Method emailMethod;
  late Method plainMethod;
  late Method ambiguousMethod;

  setUpAll(() {
    // Built by hand: the projection logic only needs the column mapping and
    // the reflective field handles, not the @Entity annotations.
    final userClass = Class<TestUser>();
    metadata = EntityMetadata<TestUser>(
      entityClass: userClass,
      entityType: TestUser,
      simpleName: 'TestUser',
      tableName: 'users',
      columns: const [
        ColumnMetadata(name: 'id', property: 'id', fieldType: int, isId: true),
        ColumnMetadata(name: 'email_address', property: 'email', fieldType: String),
        ColumnMetadata(name: 'first_name', property: 'firstName', fieldType: String),
        ColumnMetadata(name: 'last_name', property: 'lastName', fieldType: String),
        ColumnMetadata(name: 'user_age', property: 'age', fieldType: int),
        ColumnMetadata(name: 'is_active', property: 'active', fieldType: bool),
      ],
      relationships: const [],
      indexes: const [],
      fields: {for (final field in userClass.getFields()) field.getName(): field},
    );

    final repository = Class<ProjectionRepository>();
    activeMethod = repository.getMethod('findByActiveTrue')!;
    typeMethod = repository.getMethod('findByActiveTrueType')!;
    emailMethod = repository.getMethod('findByEmail')!;
    plainMethod = repository.getMethod('withoutProjection')!;
    ambiguousMethod = repository.getMethod('ambiguous')!;
  });

  TestUser user({String email = 'ada@example.com', int age = 36}) =>
      TestUser.withValues(email: email, age: age, firstName: 'Ada', active: true);

  group('DynamicProjection.resolve', () {
    test('finds a Class parameter and keeps the selected type', () {
      final projection = DynamicProjection.resolve(
        activeMethod,
        [Class<ProjectedUser>()],
      );

      expect(projection, isNotNull);
      expect(projection!.getParameterIndex(), 0);
      expect(projection.getParameterName(), 'projection');
      expect(projection.getProjectionType().getSimpleName(), 'ProjectedUser');
    });

    test('returns null when the method has no Class parameter', () {
      expect(DynamicProjection.resolve(plainMethod, ['ada@example.com']), isNull);
    });

    test('accepts a runtime Type selector', () {
      final projection = DynamicProjection.resolve(typeMethod, [ProjectedUser]);

      expect(projection, isNotNull);
      expect(projection!.getProjectionType().getSimpleName(), 'ProjectedUser');
    });

    test('rejects more than one Class parameter', () {
      expect(
        () => DynamicProjection.resolve(
          ambiguousMethod,
          [Class<ProjectedUser>(), Class<ProjectedUser>()],
        ),
        throwsA(isA<DynamicProjectionException>()),
      );
    });

    test('rejects a non-Class argument', () {
      expect(
        () => DynamicProjection.resolve(activeMethod, ['not a class']),
        throwsA(isA<DynamicProjectionException>()),
      );
    });

    test('rejects a Class without a concrete type', () {
      expect(
        () => DynamicProjection.resolve(activeMethod, [Class<dynamic>()]),
        throwsA(isA<DynamicProjectionException>()),
      );
    });

    test('removes only the projection argument', () {
      final projection = DynamicProjection.resolve(
        emailMethod,
        ['ada@example.com', Class<ProjectedUser>()],
      )!;

      expect(projection.withoutArgument(['ada@example.com', Class<ProjectedUser>()]), [
        'ada@example.com',
      ]);
    });
  });

  group('DynamicProjection.project', () {
    test('builds a concrete DTO from entity properties', () {
      final projection = DynamicProjection.resolve(
        activeMethod,
        [Class<ProjectedUser>()],
      )!;

      final projected = projection.project(user(), metadata) as ProjectedUser;

      expect(projected.email, 'ada@example.com');
      expect(projected.age, 36);
    });

    test('returns the entity when the projection accepts it', () {
      final entity = user();
      final projection = DynamicProjection.resolve(
        activeMethod,
        [Class<TestUser>()],
      )!;

      expect(projection.project(entity, metadata), same(entity));
    });

    test('rejects an interface projection the entity does not implement', () {
      final projection = DynamicProjection.resolve(
        activeMethod,
        [Class<UnimplementedView>()],
      )!;

      expect(
        () => projection.project(user(), metadata),
        throwsA(isA<DynamicProjectionException>()),
      );
    });
  });

  group('ProxyableRepository dynamic projections', () {
    ProxyableRepository proxy(FakeDatabaseClient client) => ProxyableRepository(
          repositoryClass: Class<ProjectionRepository>(),
          metadata: metadata,
          client: client,
          dialect: const SqliteDialect(),
        );

    Map<String, Object?> row() => {
          'id': 7,
          'email_address': 'ada@example.com',
          'first_name': 'Ada',
          'last_name': 'Lovelace',
          'user_age': 36,
          'is_active': 1,
        };

    test('projects every row of a collection result', () async {
      final client = FakeDatabaseClient(defaultRows: [row()]);
      final repository = proxy(client);

      final rows = await (repository as dynamic).findByActiveTrue(Class<ProjectedUser>());

      expect(rows, hasLength(1));
      expect(rows.single, isA<ProjectedUser>());
      expect((rows.single as ProjectedUser).email, 'ada@example.com');
      expect((rows.single as ProjectedUser).age, 36);
    });

    test('removes the projection argument before binding the query', () async {
      final client = FakeDatabaseClient(defaultRows: [row()]);
      final repository = proxy(client);

      final projected = await (repository as dynamic).findByEmail('ada@example.com', Class<ProjectedUser>());

      expect(client.recorded.single.parameters, ['ada@example.com']);
      expect(projected, isA<ProjectedUser>());
      expect((projected as ProjectedUser).email, 'ada@example.com');
    });
  });
}
