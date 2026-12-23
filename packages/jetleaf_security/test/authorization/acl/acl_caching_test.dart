import 'package:jetleaf_security/src/authorization/acl/acl.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_cache.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_entry.dart';
import 'package:jetleaf_security/src/authorization/acl/acl_service.dart';
import 'package:jetleaf_security/src/authorization/acl/object_identity.dart';
import 'package:jetleaf_security/src/authorization/acl/permission.dart';
import 'package:jetleaf_security/src/authorization/acl/sid.dart';
import 'package:test/test.dart';

final class RecordingAclCache implements AclCache {
  final Map<ObjectIdentity, Acl> store = {};
  int gets = 0;
  int puts = 0;
  int evictions = 0;
  int clears = 0;

  @override
  Acl? get(ObjectIdentity objectIdentity) {
    gets++;
    return store[objectIdentity];
  }

  @override
  void put(Acl acl) {
    puts++;
    store[acl.objectIdentity] = acl;
  }

  @override
  void evict(ObjectIdentity objectIdentity) {
    evictions++;
    store.remove(objectIdentity);
  }

  @override
  void clear() {
    clears++;
    store.clear();
  }
}

void main() {
  const identity = SimpleObjectIdentity(type: 'report', identifier: 7);
  const owner = PrincipalSid('owner');
  const alice = PrincipalSid('alice');
  const read = BasicPermission('read');

  group('NoOpAclCache', () {
    test('never stores anything', () {
      const cache = NoOpAclCache();
      final acl = Acl(objectIdentity: identity, owner: owner);
      cache.put(acl);
      expect(cache.get(identity), isNull);
      cache.evict(identity);
      cache.clear();
    });
  });

  group('CachingAclService', () {
    late InMemoryAclService delegate;
    late RecordingAclCache cache;
    late CachingAclService service;

    setUp(() {
      delegate = InMemoryAclService();
      delegate.createAcl(identity, owner);
      cache = RecordingAclCache();
      service = CachingAclService(delegate: delegate, cache: cache);
    });

    test('reads through the cache on the first call and hits it afterwards', () {
      final first = service.findAcl(identity);
      expect(first, isNotNull);
      expect(cache.gets, equals(1));
      expect(cache.puts, equals(1));

      final second = service.findAcl(identity);
      expect(second, equals(first));
      expect(cache.gets, equals(2));
      expect(cache.puts, equals(1));
    });

    test('readAcl caches the value and returns it on a hit', () {
      service.readAcl(identity);
      service.readAcl(identity);
      expect(cache.puts, equals(1));
      expect(cache.store[identity], isNotNull);
    });

    test('inserting an entry refreshes the cached ACL', () {
      service.readAcl(identity);
      service.insertEntry(
        identity,
        AclEntry.grant(sid: alice, permission: read),
      );

      expect(cache.store[identity]?.entries, hasLength(1));
    });

    test('deleting an ACL evicts the cached value', () {
      service.readAcl(identity);
      service.deleteAcl(identity);

      expect(cache.evictions, equals(1));
      expect(cache.store[identity], isNull);
    });

    test('a no-op cache leaves the delegate results unchanged', () {
      final plain = CachingAclService(delegate: delegate);
      expect(plain.readAcl(identity), equals(delegate.readAcl(identity)));
    });
  });
}
