// test/query/jql_parser_test.dart
//
// Unit tests for the JQL tokenizer, parser and translator. Metadata is built by
// hand so these tests need no AOT registry or database driver.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data/src/exception/mapping_exception.dart';
import 'package:jetleaf_data/src/mapping/column_metadata.dart';
import 'package:jetleaf_data/src/mapping/default_entity_metadata_registry.dart';
import 'package:jetleaf_data/src/mapping/entity_metadata.dart';
import 'package:jetleaf_data/src/mapping/relationship_metadata.dart';
import 'package:test/test.dart';

/// Root entity for the JQL tests, with an embedded path and a to-one
/// relationship.
final class _JqlUser {
  int id = 0;
  String email = '';
  int age = 0;
  bool active = false;
}

/// Target of the `profile` relationship.
final class _JqlProfile {
  String bio = '';
}

/// Builds the root metadata used by every test.
EntityMetadata<_JqlUser> _userMetadata() => EntityMetadata<_JqlUser>(
      entityClass: Class<_JqlUser>(null, PackageNames.DATA),
      entityType: _JqlUser,
      simpleName: '_JqlUser',
      tableName: 'jql_users',
      columns: const [
        ColumnMetadata(name: 'id', property: 'id', fieldType: int, isId: true),
        ColumnMetadata(name: 'email', property: 'email', fieldType: String),
        ColumnMetadata(name: 'age', property: 'age', fieldType: int),
        ColumnMetadata(name: 'active', property: 'active', fieldType: bool),
        ColumnMetadata(name: 'address_city', property: 'address.city', fieldType: String),
        ColumnMetadata(name: 'address_zip', property: 'address.zip', fieldType: int),
      ],
      relationships: const [
        RelationshipMetadata(
          property: 'profile',
          fieldType: _JqlProfile,
          type: RelationshipType.oneToOne,
          targetEntity: _JqlProfile,
          joinColumn: 'profile_id',
        ),
      ],
      indexes: const [],
      fields: const {},
    );

/// Builds a registry that knows the relationship target.
DefaultEntityMetadataRegistry _registry() {
  final registry = DefaultEntityMetadataRegistry();
  registry.register(
    EntityMetadata<_JqlProfile>(
      entityClass: Class<_JqlProfile>(null, PackageNames.DATA),
      entityType: _JqlProfile,
      simpleName: '_JqlProfile',
      tableName: 'jql_profiles',
      columns: const [
        ColumnMetadata(name: 'id', property: 'id', fieldType: String, isId: true),
        ColumnMetadata(name: 'bio', property: 'bio', fieldType: String),
      ],
      relationships: const [],
      indexes: const [],
      fields: const {},
    ),
  );
  return registry;
}

void main() {
  late EntityMetadata<_JqlUser> metadata;
  late DefaultEntityMetadataRegistry registry;

  setUp(() {
    metadata = _userMetadata();
    registry = _registry();
  });

  JqlQuery translate(String jql, {Map<String, Object?> named = const {}}) {
    final statement = JqlParser.parse(jql, methodName: 'test');
    return JqlTranslator.translate(
      statement,
      metadata: metadata,
      named: named,
      registry: registry,
      methodName: 'test',
    );
  }

  List<Part> parts(JqlQuery query) =>
      query.criteria.getPredicate()!.getParts().toList();

  Criterion? predicate(String jql, {Map<String, Object?> named = const {}}) =>
      translate(jql, named: named).criteria.getPredicate();

  group('SELECT', () {
    test('parses entity, alias, distinct, order, limit and offset', () {
      final query = translate(
        'SELECT DISTINCT u FROM _JqlUser AS u ORDER BY u.age DESC, u.email ASC LIMIT 10 OFFSET 5',
      );

      expect(query.criteria.getType(), QueryType.select);
      expect(query.criteria.isDistinct(), isTrue);
      expect(query.criteria.getLimit(), 10);
      expect(query.criteria.getOffset(), 5);
      expect(
        query.criteria.getSort().toList().map((order) => (order.getProperty(), order.getDirection())),
        [('age', SortDirection.DESC), ('email', SortDirection.ASC)],
      );
    });

    test('accepts * as the projection', () {
      expect(
        () => translate('SELECT * FROM _JqlUser'),
        returnsNormally,
      );
    });

    test('accepts the table name as the entity', () {
      expect(
        () => translate('SELECT * FROM jql_users'),
        returnsNormally,
      );
    });

    test('ORDER BY defaults to ascending', () {
      final query = translate('SELECT * FROM _JqlUser ORDER BY age');
      expect(query.criteria.getSort().toList().first.getDirection(), SortDirection.ASC);
    });
  });

  group('comparison operators', () {
    final cases = <String, PartOperator>{
      '=': PartOperator.equals,
      '<>': PartOperator.notEquals,
      '!=': PartOperator.notEquals,
      '>': PartOperator.greaterThan,
      '>=': PartOperator.greaterThanEqual,
      '<': PartOperator.lessThan,
      '<=': PartOperator.lessThanEqual,
    };

    cases.forEach((symbol, operator) {
      test('parses $symbol as ${operator.getOperatorName()}', () {
        final query = translate(
          'SELECT * FROM _JqlUser WHERE age $symbol :age',
          named: {'age': 30},
        );
        expect(parts(query).single.getOperator(), operator);
        expect(query.criteria.getValues(), [30]);
      });
    });

    test('parses LIKE and NOT LIKE', () {
      expect(
        parts(translate("SELECT * FROM _JqlUser WHERE email LIKE '%ada%'")).single.getOperator(),
        PartOperator.like,
      );
      expect(
        parts(translate("SELECT * FROM _JqlUser WHERE email NOT LIKE '%ada%'")).single.getOperator(),
        PartOperator.notLike,
      );
    });

    test('parses IS NULL and IS NOT NULL', () {
      expect(
        parts(translate('SELECT * FROM _JqlUser WHERE email IS NULL')).single.getOperator(),
        PartOperator.isNull,
      );
      expect(
        parts(translate('SELECT * FROM _JqlUser WHERE email IS NOT NULL')).single.getOperator(),
        PartOperator.isNotNull,
      );
    });

    test('parses BETWEEN with two ordered values', () {
      final query = translate(
        'SELECT * FROM _JqlUser WHERE age BETWEEN :low AND :high',
        named: {'low': 18, 'high': 65},
      );
      expect(parts(query).single.getOperator(), PartOperator.between);
      expect(query.criteria.getValues(), [18, 65]);
    });

    test('parses IN with a parameter', () {
      final query = translate(
        'SELECT * FROM _JqlUser WHERE age IN :ages',
        named: {'ages': [1, 2, 3]},
      );
      expect(parts(query).single.getOperator(), PartOperator.in_);
      expect(query.criteria.getValues(), [
        [1, 2, 3],
      ]);
    });

    test('parses IN with a literal list as one operand', () {
      final query = translate('SELECT * FROM _JqlUser WHERE age IN (1, 2, 3)');
      expect(parts(query).single.getOperator(), PartOperator.in_);
      expect(query.criteria.getValues(), [
        [1, 2, 3],
      ]);
    });

    test('parses NOT IN', () {
      final query = translate(
        'SELECT * FROM _JqlUser WHERE age NOT IN :ages',
        named: {'ages': [1, 2]},
      );
      expect(parts(query).single.getOperator(), PartOperator.notIn);
    });
  });

  group('boolean structure', () {
    test('AND binds more tightly than OR', () {
      final root = predicate('SELECT * FROM _JqlUser WHERE age = 1 OR age = 2 AND age = 3');
      expect(root, isA<CompositeCriterion>());
      final composite = root! as CompositeCriterion;
      expect(composite.isOr(), isTrue);
      expect(composite.getChildren(), hasLength(2));
      final right = composite.getChildren()[1] as CompositeCriterion;
      expect(right.isAnd(), isTrue);
    });

    test('parentheses override precedence', () {
      final root = predicate('SELECT * FROM _JqlUser WHERE (age = 1 OR age = 2) AND age = 3');
      final composite = root! as CompositeCriterion;
      expect(composite.isAnd(), isTrue);
      expect((composite.getChildren().first as CompositeCriterion).isOr(), isTrue);
    });

    test('NOT is pushed into the leaves via De Morgan', () {
      final root = predicate('SELECT * FROM _JqlUser WHERE NOT (age = 1 AND email = :email)',
          named: {'email': 'a'});
      final composite = root! as CompositeCriterion;
      expect(composite.isOr(), isTrue);
      expect(
        composite.getChildren().map((child) => (child as PartCriterion).getPart().getOperator()),
        [PartOperator.notEquals, PartOperator.notEquals],
      );
    });

    test('double negation cancels', () {
      final root = predicate('SELECT * FROM _JqlUser WHERE NOT NOT age = 1');
      expect((root! as PartCriterion).getPart().getOperator(), PartOperator.equals);
    });

    test('NOT BETWEEN expands to an OR of the out-of-range comparisons', () {
      final query = translate(
        'SELECT * FROM _JqlUser WHERE age NOT BETWEEN :low AND :high',
        named: {'low': 10, 'high': 20},
      );
      final composite = query.criteria.getPredicate()! as CompositeCriterion;
      expect(composite.isOr(), isTrue);
      expect(
        composite.getChildren().map((child) => (child as PartCriterion).getPart().getOperator()),
        [PartOperator.lessThan, PartOperator.greaterThan],
      );
      expect(query.criteria.getValues(), [10, 20]);
    });

    test('negated IS NULL becomes IS NOT NULL', () {
      final root = predicate('SELECT * FROM _JqlUser WHERE NOT email IS NULL');
      expect((root! as PartCriterion).getPart().getOperator(), PartOperator.isNotNull);
    });
  });

  group('property paths', () {
    test('resolves an embedded path to its flattened property', () {
      final query = translate('SELECT * FROM _JqlUser WHERE address.city = :city',
          named: {'city': 'Paris'});
      expect(parts(query).single.getProperty(), 'address.city');
    });

    test('resolves a relationship path through the registry', () {
      final query = translate('SELECT * FROM _JqlUser WHERE profile.bio = :bio',
          named: {'bio': 'hi'});
      expect(parts(query).single.getProperty(), 'profile.bio');
    });

    test('strips the alias qualifier', () {
      final query = translate('SELECT * FROM _JqlUser u WHERE u.address.zip = 75001');
      expect(parts(query).single.getProperty(), 'address.zip');
    });

    test('rejects an unknown property', () {
      expect(
        () => translate('SELECT * FROM _JqlUser WHERE nope = 1'),
        throwsA(isA<QueryDerivationException>()),
      );
    });

    test('rejects an entity mismatch', () {
      expect(
        () => translate('SELECT * FROM OtherEntity'),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('parameters', () {
    test('repeated parameters append their value each time', () {
      final query = translate(
        'SELECT * FROM _JqlUser WHERE email = :value OR age = :value',
        named: {'value': 'x'},
      );
      expect(query.criteria.getValues(), ['x', 'x']);
    });

    test('an unbound parameter is a derivation error', () {
      expect(
        () => translate('SELECT * FROM _JqlUser WHERE email = :missing'),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('UPDATE and DELETE', () {
    test('UPDATE resolves assignments and keeps where values separate', () {
      final query = translate(
        'UPDATE _JqlUser u SET u.email = :email, u.age = :age WHERE u.id = :id',
        named: {'email': 'a@b.c', 'age': 3, 'id': 7},
      );

      expect(query.criteria.getType(), QueryType.update);
      expect(query.assignments.map((a) => (a.property, a.value)), [
        ('email', 'a@b.c'),
        ('age', 3),
      ]);
      expect(query.criteria.getValues(), [7]);
    });

    test('DELETE builds delete criteria', () {
      final query = translate(
        'DELETE FROM _JqlUser u WHERE u.active = TRUE',
      );
      expect(query.criteria.getType(), QueryType.delete);
      expect(query.criteria.getValues(), [true]);
    });

    test('DELETE without FROM is accepted', () {
      expect(
        () => translate('DELETE _JqlUser WHERE active = FALSE'),
        returnsNormally,
      );
    });

    test('UPDATE rejects assigning a relationship', () {
      expect(
        () => translate('UPDATE _JqlUser u SET u.profile = :profile',
            named: {'profile': 'x'}),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });

  group('unsupported constructs', () {
    final invalid = <String, String>{
      'join': 'SELECT * FROM _JqlUser u JOIN orders o ON o.owner = u.id',
      'subquery': 'SELECT * FROM _JqlUser WHERE age IN (SELECT age FROM other)',
      'function': 'SELECT * FROM _JqlUser WHERE LOWER(email) = :email',
      'aggregate projection': 'SELECT COUNT(*) FROM _JqlUser',
      'explicit projection': 'SELECT id, email FROM _JqlUser',
      'group by': 'SELECT * FROM _JqlUser GROUP BY age',
      'union': 'SELECT * FROM _JqlUser UNION SELECT * FROM other',
      'missing FROM': 'SELECT *',
      'unknown operator': 'SELECT * FROM _JqlUser WHERE age ~~ 1',
      'unterminated string': "SELECT * FROM _JqlUser WHERE email = 'oops",
    };

    invalid.forEach((label, jql) {
      test('rejects $label', () {
        expect(
          () => translate(jql),
          throwsA(isA<QueryDerivationException>()),
        );
      });
    });

    test('names the unsupported construct', () {
      expect(
        () => translate('SELECT * FROM _JqlUser u JOIN orders o ON o.owner = u.id'),
        throwsA(
          isA<QueryDerivationException>().having(
            (error) => error.message,
            'message',
            contains('join'),
          ),
        ),
      );
    });
  });

  group('tokenizer', () {
    test('produces an EOF token and decodes literals', () {
      final tokens = JqlTokenizer.tokenize("SELECT * FROM X WHERE a = 'it''s' AND b = :p");
      expect(tokens.last.type, JqlTokenType.eof);
      expect(tokens.where((token) => token.type == JqlTokenType.string).single.literal, "it's");
      expect(tokens.where((token) => token.type == JqlTokenType.parameter).single.literal, 'p');
    });

    test('rejects unexpected characters', () {
      expect(
        () => JqlTokenizer.tokenize('SELECT * FROM X WHERE a = #'),
        throwsA(isA<QueryDerivationException>()),
      );
    });
  });
}
