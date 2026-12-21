import 'dart:io';

import 'package:jetleaf_data/_plugin/lazy/lazy_manifest_writer.dart';
import 'package:jetleaf_data/_plugin/lazy/lazy_relationship_writer.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('LazyRelationshipWriter', () {
    late Directory fixture;
    late List<String> logs;

    setUp(() {
      fixture = Directory.systemTemp.createTempSync('lazy_writer_test_');
      logs = [];

      _write(fixture, 'pubspec.yaml', '''
name: fixture_app
environment:
  sdk: ^3.13.0
''');
      _write(fixture, 'lib/annotations.dart', '''
class Entity {
  const Entity();
}

class Id {
  const Id();
}

class Lazy {
  final String? foreignKey;
  final String? mappedBy;
  const Lazy({this.foreignKey, this.mappedBy});
}

class OneToMany {
  final String? mappedBy;
  const OneToMany({this.mappedBy});
}

class ManyToOne {
  const ManyToOne();
}

class ManyToMany {
  final String? mappedBy;
  const ManyToMany({this.mappedBy});
}
''');
      _write(fixture, 'lib/profile.dart', '''
import 'annotations.dart';

@Entity()
class Profile {
  @Id()
  String? id;

  Profile();
}
''');
      _write(fixture, 'lib/order.dart', '''
import 'annotations.dart';

@Entity()
class Order {
  @Id()
  String? id;

  String? customerId;

  Order();
}
''');
    });

    tearDown(() => fixture.deleteSync(recursive: true));

    Future<int> emit({ArtifactSink? artifacts}) =>
        LazyRelationshipWriter(
          manifestWriter: JsonLazyManifestWriter(
            artifactSink: artifacts,
            owner: 'jetleaf.data.lazy',
          ),
        ).emitProjectLazyAccessors(
          projectRoot: fixture,
          packageName: 'fixture_app',
          log: logs.add,
          artifacts: artifacts,
        );

    File generated() => File(
      p.join(fixture.path, 'lib/_jetleaf/proxies/data/lazy/user.lazy.dart'),
    );

    test('generates a cached reference and explicit async accessor', () async {
      _write(fixture, 'lib/user.dart', '''
import 'annotations.dart';
import 'order.dart';
import 'profile.dart';

@Entity()
class User {
  @Id()
  String? id;

  @Lazy(foreignKey: 'profileId')
  Profile? profile;

  String? profileId;

  @Lazy(mappedBy: 'customerId')
  List<Order> orders = [];

  @Lazy()
  Profile? derivedProfile;

  User();
}
''');

      expect(await emit(), 1, reason: logs.join('\n'));

      expect(generated().existsSync(), isTrue);
      final source = generated().readAsStringSync();

      expect(source, contains(r'extension $UserLazy on User'));
      expect(source, contains('LazyReference<Profile> get profileReference'));
      expect(source, contains('Future<Profile?> loadProfile('));
      expect(source, contains('foreignKey: this.profileId'));
      expect(source, contains('foreignKey: this.derivedProfile?.id'));
      expect(
        source,
        contains('LazyReference<List<Order>> get ordersReference'),
      );
      expect(source, contains('Future<List<Order>> loadOrders('));
      expect(source, contains("mappedBy: 'customerId'"));
      expect(source, contains('ownerId: this.id'));
      expect(source, contains("import 'package:fixture_app/user.dart';"));
      expect(source, contains("import 'package:fixture_app/order.dart';"));
      expect(source, contains("import 'package:fixture_app/profile.dart';"));
      expect(source, contains('not** a transparent Hibernate-style proxy'));

      final manifest = File(
        p.join(fixture.path, '.jetleaf/proxy/lazy_manifest.json'),
      ).readAsStringSync();
      expect(manifest, contains('"generator": "jetleaf_data_lazy"'));
      expect(manifest, contains('"entity": "User"'));
      expect(manifest, contains(r'"extension": "$UserLazy"'));
      expect(manifest, contains('"properties": ['));
      expect(manifest, contains('"profile"'));
      expect(manifest, contains('"orders"'));
    });

    test('is deterministic across runs', () async {
      _write(fixture, 'lib/user.dart', '''
import 'annotations.dart';
import 'profile.dart';

@Entity()
class User {
  @Id()
  String? id;

  @Lazy(foreignKey: 'profileId')
  Profile? profile;

  String? profileId;

  User();
}
''');

      expect(await emit(), 1);
      final first = generated().readAsStringSync();

      expect(await emit(), 1);
      final second = generated().readAsStringSync();

      expect(second, first);
    });

    test('generates nothing without @Lazy', () async {
      _write(fixture, 'lib/user.dart', '''
import 'annotations.dart';
import 'profile.dart';

@Entity()
class User {
  @Id()
  String? id;

  Profile? profile;

  User();
}
''');

      expect(await emit(), 0);
      expect(generated().existsSync(), isFalse);
    });

    test('reports an unresolvable foreign key and writes nothing', () async {
      _write(fixture, 'lib/opaque.dart', '''
class Opaque {
  Opaque();
}
''');
      _write(fixture, 'lib/user.dart', '''
import 'annotations.dart';
import 'opaque.dart';

@Entity()
class User {
  @Id()
  String? id;

  @Lazy()
  Opaque? opaque;

  User();
}
''');

      expect(await emit(), 0);
      expect(generated().existsSync(), isFalse);
      expect(logs.join('\n'), contains('JDL101'));
    });

    test('skips many-to-many batched loading and reports it', () async {
      _write(fixture, 'lib/user.dart', '''
import 'annotations.dart';
import 'order.dart';

@Entity()
class User {
  @Id()
  String? id;

  @Lazy(mappedBy: 'customerId')
  @ManyToMany(mappedBy: 'customerId')
  List<Order> orders = [];

  User();
}
''');

      expect(await emit(), 0);
      expect(logs.join('\n'), contains('JDL101'));
    });

    test('writes through the artifact sink with its owner', () async {
      _write(fixture, 'lib/user.dart', '''
import 'annotations.dart';
import 'profile.dart';

@Entity()
class User {
  @Id()
  String? id;

  @Lazy(foreignKey: 'profileId')
  Profile? profile;

  String? profileId;

  User();
}
''');

      final sink = _RecordingArtifactSink();
      expect(await emit(artifacts: sink), 1);

      expect(generated().existsSync(), isFalse);
      expect(sink.owners.values.toSet(), {'jetleaf.data.lazy'});
      expect(
        sink.contents.keys,
        containsAll([
          'lib/_jetleaf/proxies/data/lazy/user.lazy.dart',
          '.jetleaf/proxy/lazy_manifest.json',
        ]),
      );
      expect(
        sink.contents['lib/_jetleaf/proxies/data/lazy/user.lazy.dart'],
        contains(r'extension $UserLazy on User'),
      );
    });
  });
}

final class _RecordingArtifactSink implements ArtifactSink {
  final Map<String, String> contents = {};
  final Map<String, String> owners = {};

  @override
  Future<void> write({
    required String relativePath,
    required String content,
    required String owner,
  }) async {
    contents[relativePath] = content;
    owners[relativePath] = owner;
  }

  @override
  Future<bool> delete({
    required String relativePath,
    required String owner,
  }) async {
    if (owners[relativePath] != owner) return false;
    owners.remove(relativePath);
    contents.remove(relativePath);
    return true;
  }

  @override
  Set<String> listOwned(String owner) => {
    for (final entry in owners.entries)
      if (entry.value == owner) entry.key,
  };
}

void _write(Directory root, String relativePath, String content) {
  final file = File(p.join(root.path, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}
