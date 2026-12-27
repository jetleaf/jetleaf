// test/mapping/fetch_join_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';

@Entity()
@Table(name: 'fetch_authors')
class FetchAuthor {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? name;
}

@Entity()
@Table(name: 'fetch_books')
class FetchBook {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? title;

  @ManyToOne(targetEntity: ClassType<FetchAuthor>(), fetch: FetchType.eager)
  FetchAuthor? author;
}

void main() {
  setUpAll(ensureAotRegistered);

  test('eager to-one is joined and projected with an alias', () {
    final metadata = EntityMetadataRegistry.instance.get<FetchBook>();
    final rendered = const SqliteDialect().renderQuery(
      QueryCriteria.select(metadata: metadata, limit: 1),
    );

    expect(rendered.getSql(), contains('LEFT JOIN "fetch_authors" AS "f_author"'));
    expect(rendered.getSql(), contains('"f_author"."id" AS "f_author_id"'));
    expect(rendered.getSql(), contains('"f_author"."name" AS "f_author_name"'));
  });

  test('row mapper hydrates the fetched relationship', () {
    final metadata = EntityMetadataRegistry.instance.get<FetchBook>();
    final mapper = EntityRowMapper<FetchBook>(metadata, null, EntityMetadataRegistry.instance);

    final book = mapper.mapRow({
      'id': 1,
      'title': 'Dart',
      'f_author_id': 7,
      'f_author_name': 'Ada',
    });

    expect(book.author, isNotNull);
    expect(book.author!.id, 7);
    expect(book.author!.name, 'Ada');
  });

  test('row mapper leaves the relationship null when no fetched column has a value', () {
    final metadata = EntityMetadataRegistry.instance.get<FetchBook>();
    final mapper = EntityRowMapper<FetchBook>(metadata, null, EntityMetadataRegistry.instance);

    final book = mapper.mapRow({'id': 1, 'title': 'Dart', 'f_author_id': null, 'f_author_name': null});

    expect(book.author, isNull);
  });
}