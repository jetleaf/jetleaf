// test/repository/reactive/reactive_streaming_test.dart
//
// Self-contained semantics tests for the reactive repository layer. A small
// in-memory executor stands in for a store, so these tests need no AOT
// registry or database driver.

import 'dart:async';

import 'package:jetleaf_data/jetleaf_data.dart' show DataAccessException;
import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/reactive.dart';
import 'package:jetleaf_data/repository.dart';
import 'package:test/test.dart';

class _Item {
  final int id;
  _Item(this.id);
}

/// A [RepositoryExecutor] over a list, counting what the reactive layer asks
/// of it so laziness and cancellation are observable.
class _MemoryExecutor extends RepositoryExecutor {
  final List<_Item> items;
  int pageReads = 0;
  int saves = 0;
  int idLookups = 0;
  bool failOnSecondPage = false;

  _MemoryExecutor(this.items);

  @override
  Future<Page<T>> findPage<T, ID>(Pageable pageable, Repository<T, ID> repository) async {
    pageReads++;
    if (failOnSecondPage && pageReads == 2) {
      throw DataAccessException('boom');
    }

    final slice = items.skip(pageable.getOffset()).take(pageable.getPageSize()).cast<T>().toList();
    return SimplePage<T>(slice, pageable, items.length);
  }

  @override
  Future<Iterable<T>> findAllById<T, ID>(Iterable<ID> ids, Repository<T, ID> repository) async {
    idLookups++;
    final wanted = ids.toSet();
    return items.where((item) => wanted.contains(item.id)).cast<T>();
  }

  @override
  Future<S> save<T, ID, S extends T>(S entity, Repository<T, ID> repository) async {
    saves++;
    return entity;
  }
}

void main() {
  test('findAll streams every page', () async {
    final executor = _MemoryExecutor([for (var i = 1; i <= 5; i++) _Item(i)]);
    final repo = SimpleReactiveRepository<_Item, int>.fromExecutor(executor, batchSize: 2);

    expect((await repo.findAll().toList()).map((item) => item.id), [1, 2, 3, 4, 5]);
    expect(executor.pageReads, 3, reason: 'pages of 2, 2 and 1');
  });

  test('findAll on an empty store emits nothing', () async {
    final executor = _MemoryExecutor([]);
    final repo = SimpleReactiveRepository<_Item, int>.fromExecutor(executor, batchSize: 2);

    expect(await repo.findAll().toList(), isEmpty);
    expect(executor.pageReads, 1, reason: 'one probe discovers the empty page');
  });

  test('cancelling the subscription stops page reads', () async {
    final executor = _MemoryExecutor([for (var i = 1; i <= 5; i++) _Item(i)]);
    final repo = SimpleReactiveRepository<_Item, int>.fromExecutor(executor, batchSize: 2);

    expect((await repo.findAll().first).id, 1);
    expect(executor.pageReads, 1, reason: 'the second page is never requested');
  });

  test('a store error is forwarded as a stream error', () async {
    final executor = _MemoryExecutor([for (var i = 1; i <= 5; i++) _Item(i)])
      ..failOnSecondPage = true;
    final repo = SimpleReactiveRepository<_Item, int>.fromExecutor(executor, batchSize: 2);

    await expectLater(
      repo.findAll(),
      emitsInOrder([isA<_Item>(), isA<_Item>(), emitsError(isA<DataAccessException>())]),
    );
  });

  test('findPage returns the requested slice and the total', () async {
    final executor = _MemoryExecutor([for (var i = 1; i <= 5; i++) _Item(i)]);
    final repo = SimpleReactiveRepository<_Item, int>.fromExecutor(executor, batchSize: 2);

    final page = await repo.findPage(PageRequest(1, 2));

    expect(page.getContent().map((item) => item.id), [3, 4]);
    expect(page.getTotalElements(), 5);
  });

  test('saveAll is lazy', () async {
    final executor = _MemoryExecutor([]);
    final repo = SimpleReactiveRepository<_Item, int>.fromExecutor(executor);

    await repo.saveAll([_Item(1), _Item(2)]).take(1).toList();

    expect(executor.saves, 1);
  });

  test('findAllById looks identifiers up in chunks', () async {
    final executor = _MemoryExecutor([for (var i = 1; i <= 3; i++) _Item(i)]);
    final repo = SimpleReactiveRepository<_Item, int>.fromExecutor(executor, batchSize: 2);

    expect((await repo.findAllById([1, 2, 3]).toList()).map((item) => item.id), [1, 2, 3]);
    expect(executor.idLookups, 2, reason: 'one lookup for [1, 2] and one for [3]');
  });
}
