import '../../../paging/pageable.dart';
import '../../../paging/sort.dart';
import '../simple_jetleaf_repository.dart';

/// Maps a repository member name and its arguments onto the CRUD surface of
/// [SimpleJetleafRepository].
class RepositoryCrudDispatcher {
  final SimpleJetleafRepository<dynamic, Object?> simple;

  const RepositoryCrudDispatcher({required this.simple});

  // =========================================================================

  Future<dynamic> dispatchCrud(String name, List<Object?> positional) async {
    dynamic single() => positional.isNotEmpty ? positional[0] : null;

    switch (name) {
      case 'findById':
        return simple.findById(single() as Object);
      case 'existsById':
        return simple.existsById(single() as Object);
      case 'findAll':
        return simple.findAll();
      case 'findAllById':
        return simple.findAllById((single() as Iterable).cast<Object>());
      case 'save':
        return simple.save(single());
      case 'saveAll':
        return simple.saveAll((single() as Iterable).cast());
      case 'saveAndFlush':
        return simple.saveAndFlush(single());
      case 'saveAllAndFlush':
        return simple.saveAllAndFlush((single() as Iterable).cast());
      case 'deleteById':
        return simple.deleteById(single() as Object);
      case 'delete':
        return simple.delete(single());
      case 'deleteAllById':
        return simple.deleteAllById((single() as Iterable).cast<Object>());
      case 'deleteAllByEntities':
        return simple.deleteAllByEntities((single() as Iterable).cast());
      case 'deleteAll':
        return positional.isEmpty
            ? simple.deleteAll()
            : simple.deleteAll((single() as Iterable).cast());
      case 'deleteAllInBatch':
      case 'deleteInBatch':
        return simple.deleteAllInBatch((single() as Iterable).cast());
      case 'flush':
        return simple.flush();
      case 'getCount':
      case 'count':
        return simple.count();
      case 'findAllSorted':
        return simple.findAllSorted(single() as Sort);
      case 'findPage':
        return simple.findPage(single() as Pageable);
      default:
        return _NotHandled.instance;
    }
  }

  /// Returned by [dispatch] when the member is not a CRUD operation.
  static const Object notHandled = _NotHandled.instance;
}

final class _NotHandled {
  const _NotHandled._();

  static const _NotHandled instance = _NotHandled._();
}
