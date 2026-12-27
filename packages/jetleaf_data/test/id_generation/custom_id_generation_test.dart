// test/id_generation/custom_id_generation_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:meta/meta_meta.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';
import '../support/fake_database_client.dart';

@IdGeneratorType(ClassType<TestOrderIdGenerator>())
@Target({TargetKind.field})
final class TestOrderId extends ReflectableAnnotation with EqualsAndHashCode {
  const TestOrderId();

  @override
  Type get annotationType => TestOrderId;

  @override
  List<Object?> equalizedProperties() => const [];
}

final class TestOrderIdGenerator implements IdentifierGenerator {
  @override
  String generate(IdentifierGenerationContext context) =>
      'GEN-${context.getColumn().getName()}';
}

@ValueGenerationType(ClassType<InsertTokenGenerator>(), event: GenerationEvent.insert)
@Target({TargetKind.field})
final class InsertToken extends ReflectableAnnotation with EqualsAndHashCode {
  const InsertToken();

  @override
  Type get annotationType => InsertToken;

  @override
  List<Object?> equalizedProperties() => const [];
}

final class InsertTokenGenerator implements ValueGenerator {
  @override
  String generate(ValueGenerationContext context) => 'token-${context.getEvent().name}';
}

@ValueGenerationType(ClassType<UpdateStampGenerator>(), event: GenerationEvent.update)
@Target({TargetKind.field})
final class UpdateStamp extends ReflectableAnnotation with EqualsAndHashCode {
  const UpdateStamp();

  @override
  Type get annotationType => UpdateStamp;

  @override
  List<Object?> equalizedProperties() => const [];
}

final class UpdateStampGenerator implements ValueGenerator {
  @override
  String generate(ValueGenerationContext context) => 'updated-${context.getEvent().name}';
}

@Entity()
@Table(name: 'custom_id_users')
class CustomIdUser {
  @Id()
  @TestOrderId()
  String? id;

  @Column(name: 'name')
  String? name;

  @InsertToken()
  String? token;

  @UpdateStamp()
  String? stamp;
}

void main() {
  setUpAll(ensureAotRegistered);

  test('custom @IdGeneratorType is recorded in entity metadata', () {
    final metadata = EntityMetadataRegistry.instance.get<CustomIdUser>();
    final id = metadata.getIdColumn()!;

    expect(id.isGenerated(), isTrue);
    expect(id.isDatabaseGenerated(), isFalse);
    expect(id.getGenerationStrategy(), isNull);
    expect(id.hasIdentifierGenerator(), isTrue);
    expect(id.getIdentifierGeneratorClass()!.getSimpleName(), 'TestOrderIdGenerator');
  });

  test('DDL renders a type for a generated id without a GenerationStrategy', () {
    final metadata = EntityMetadataRegistry.instance.get<CustomIdUser>();
    final sql = const SqliteDialect().buildCreateTableQuery(metadata);

    expect(sql, contains('"id" TEXT'));
  });

  test('repository runs the custom generator before insert', () async {
    final metadata = EntityMetadataRegistry.instance.get<CustomIdUser>();
    final client = FakeDatabaseClient();
    final repository = SimpleJetleafRepository<CustomIdUser, String>(
      metadata,
      client,
      const SqliteDialect(),
    );

    final user = CustomIdUser()..name = 'ada';
    await repository.save(user);

    expect(user.id, 'GEN-id');
    expect(
      client.recorded.any((statement) => statement.sql.startsWith('INSERT INTO "custom_id_users"')),
      isTrue,
    );
  });

  test('value generators run for their configured events', () async {
    final metadata = EntityMetadataRegistry.instance.get<CustomIdUser>();
    final client = FakeDatabaseClient();
    final repository = SimpleJetleafRepository<CustomIdUser, String>(
      metadata,
      client,
      const SqliteDialect(),
    );

    final user = CustomIdUser()..name = 'ada';
    await repository.save(user);

    expect(user.token, 'token-insert');
    expect(user.stamp, isNull);

    user.name = 'grace';
    await repository.save(user);

    expect(user.token, 'token-insert');
    expect(user.stamp, 'updated-update');
  });
}