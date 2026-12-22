// test/mapping/fetch_join_extended_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';
import '../support/fake_database_client.dart';

@Entity()
@Table(name: 'fj_addresses')
class FetchAddress {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? city;

  FetchAddress();
}

@Entity()
@Table(name: 'fj_profiles')
class FetchProfile {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? bio;

  @OneToOne(targetEntity: ClassType<FetchAddress>(), fetch: FetchType.lazy, joinColumn: 'address_id')
  FetchAddress? address;

  FetchProfile();
}

@Entity()
@Table(name: 'fj_people')
class FetchPerson {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? name;

  @OneToOne(targetEntity: ClassType<FetchProfile>(), fetch: FetchType.lazy, joinColumn: 'profile_id')
  FetchProfile? profile;

  FetchPerson();
}

@Entity()
@Table(name: 'fj_blogs')
class FetchBlog {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? title;

  @OneToMany(targetEntity: ClassType<FetchPost>(), mappedBy: 'blog', fetch: FetchType.eager)
  List<FetchPost>? posts;

  FetchBlog();
}

@Entity()
@Table(name: 'fj_posts')
class FetchPost {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? title;

  @ManyToOne(targetEntity: ClassType<FetchBlog>(), fetch: FetchType.lazy, joinColumn: 'blog_id')
  FetchBlog? blog;

  FetchPost();
}

void main() {
  setUpAll(ensureAotRegistered);

  group('explicit to-one fetch', () {
    test('a single explicit path is joined and projected', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchPerson>();
      final rendered = const SqliteDialect().renderQuery(
        QueryCriteria.select(metadata: metadata, fetchPaths: ['profile']),
      );

      expect(rendered.getSql(), contains('LEFT JOIN "fj_profiles" AS "f_profile"'));
      expect(rendered.getSql(), contains('"f_profile"."id" AS "f_profile_id"'));
    });

    test('QueryCriteria exposes and compares fetch paths', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchPerson>();
      final criteria = QueryCriteria.select(metadata: metadata, fetchPaths: ['profile', 'profile.address']);

      expect(criteria.getFetchPaths(), ['profile', 'profile.address']);
      expect(criteria.copyWith(fetchPaths: ['profile']).getFetchPaths(), ['profile']);
      expect(
        criteria,
        QueryCriteria.select(metadata: metadata, fetchPaths: ['profile', 'profile.address']),
      );
    });
  });

  group('nested to-one fetch', () {
    test('nested path projects and joins every prefix', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchPerson>();
      final rendered = const SqliteDialect().renderQuery(
        QueryCriteria.select(metadata: metadata, fetchPaths: ['profile.address']),
      );

      expect(rendered.getSql(), contains('LEFT JOIN "fj_profiles" AS "f_profile"'));
      expect(rendered.getSql(), contains('LEFT JOIN "fj_addresses" AS "f_profile_address"'));
      expect(rendered.getSql(), contains('"f_profile"."id" AS "f_profile_id"'));
      expect(rendered.getSql(), contains('"f_profile_address"."id" AS "f_profile_address_id"'));
      expect(rendered.getSql(), contains('"f_profile_address"."city" AS "f_profile_address_city"'));
    });

    test('row mapper hydrates the nested relationship recursively', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchPerson>();
      final mapper = EntityRowMapper<FetchPerson>(metadata, null, EntityMetadataRegistry.instance);

      final person = mapper.mapRow({
        'id': 1,
        'name': 'Ada',
        'f_profile_id': 10,
        'f_profile_bio': 'mathematician',
        'f_profile_address_id': 20,
        'f_profile_address_city': 'London',
      });

      expect(person.profile, isNotNull);
      expect(person.profile!.id, 10);
      expect(person.profile!.address, isNotNull);
      expect(person.profile!.address!.id, 20);
      expect(person.profile!.address!.city, 'London');
    });
  });

  group('absent aliases', () {
    test('row mapper ignores missing fetched aliases', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchPerson>();
      final mapper = EntityRowMapper<FetchPerson>(metadata, null, EntityMetadataRegistry.instance);

      final person = mapper.mapRow({'id': 1, 'name': 'Ada'});

      expect(person.id, 1);
      expect(person.profile, isNull);
    });

    test('row mapper ignores null fetched aliases', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchPerson>();
      final mapper = EntityRowMapper<FetchPerson>(metadata, null, EntityMetadataRegistry.instance);

      final person = mapper.mapRow({
        'id': 1,
        'f_profile_id': null,
        'f_profile_bio': null,
        'f_profile_address_id': null,
      });

      expect(person.profile, isNull);
    });

    test('invalid fetch paths are skipped safely', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchPerson>();
      final rendered = const SqliteDialect().renderQuery(
        QueryCriteria.select(metadata: metadata, fetchPaths: ['', 'missing.path', 'profile..address']),
      );

      expect(rendered.getSql(), isNot(contains('missing')));
      expect(rendered.getSql(), isNot(contains('f_profile_address')));
    });
  });

  group('to-many batching', () {
    test('eager collections are not joined into the root query', () {
      final metadata = EntityMetadataRegistry.instance.get<FetchBlog>();
      final rendered = const SqliteDialect().renderQuery(
        QueryCriteria.select(metadata: metadata, limit: 2, offset: 1),
      );

      expect(rendered.getSql(), isNot(contains('JOIN')));
      expect(rendered.getSql(), contains('LIMIT 2'));
      expect(rendered.getSql(), contains('OFFSET 1'));
    });

    test('repository batches collections by owner id with limit on the root only', () async {
      final metadata = EntityMetadataRegistry.instance.get<FetchBlog>();
      final client = FakeDatabaseClient();
      client.whenSqlContains('FROM "fj_blogs"', [
        {'id': 1, 'title': 'Dart'},
        {'id': 2, 'title': 'Spring'},
        // Duplicate owner row: it must not produce a second batch entry.
        {'id': 1, 'title': 'Dart'},
      ]);
      client.whenSqlContains('FROM "fj_posts"', [
        {'id': 100, 'title': 'first', 'blog_id': 1},
        {'id': 101, 'title': 'second', 'blog_id': 1},
        {'id': 200, 'title': 'third', 'blog_id': 2},
      ]);

      final repository = SimpleJetleafRepository<FetchBlog, int>(
        metadata,
        client,
        const SqliteDialect(),
      );

      final blogs = await repository.findAll();

      expect(blogs, hasLength(3));
      final byId = <int, FetchBlog>{};
      for (final blog in blogs) {
        if (blog.id != null) byId.putIfAbsent(blog.id!, () => blog);
      }
      expect(byId[1]!.posts!.map((post) => post.id), [100, 101]);
      expect(byId[2]!.posts!.map((post) => post.id), [200]);

      // One root query plus exactly one batched collection query.
      final batchQueries = client.recorded.where((statement) => statement.sql.contains('FROM "fj_posts"'));
      expect(batchQueries, hasLength(1));
      expect(batchQueries.single.sql, contains('"blog_id" IN (?, ?)'));
      expect(batchQueries.single.parameters, [1, 2]);
    });
  });
}