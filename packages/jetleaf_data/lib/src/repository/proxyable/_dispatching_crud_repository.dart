part of 'proxyable_repository.dart';

/// {@template jetleaf_data_dispatching_crud_repository_not_handled}
/// Sentinel returned by [_DispatchingCrudRepository.dispatchCrud] when the
/// method name is not a CRUD operation.
///
/// A distinct instance is needed because a handled method may legitimately
/// return `null`; comparing against `null` would confuse the two cases.
///
/// ### Contract and invariants
/// - There is exactly one instance, [_NotHandled.instance]; callers compare by
///   identity.
/// - It is returned, never thrown, so a caller can fall through to another
///   dispatcher (for example derived-query resolution) instead of treating the
///   call as an error.
/// {@endtemplate}
final class _NotHandled {
  /// {@template jetleaf_data_dispatching_crud_repository_not_handled_constructor}
  /// Private constructor for the sentinel.
  ///
  /// It keeps the singleton pattern: the only instance is
  /// [_NotHandled.instance], created once and shared.
  /// {@endtemplate}
  const _NotHandled._();

  /// {@template jetleaf_data_dispatching_crud_repository_not_handled_instance}
  /// The single sentinel instance.
  ///
  /// Compare by identity against this value (`result == _NotHandled.instance`).
  /// Do not create another `_NotHandled`: the constructor is private and a
  /// second instance would break the identity check.
  /// {@endtemplate}
  static const _NotHandled instance = _NotHandled._();
}

/// {@template jetleaf_data_dispatching_crud_repository}
/// Resolves CRUD repository methods against one [SimpleJetleafRepository].
///
/// It is the CRUD half of the proxyable repository dispatch: given a method
/// name and its positional arguments, it calls the matching simple-repository
/// operation and returns its result. A name it does not recognize returns
/// [_NotHandled.instance] so the caller can fall through to derived-query
/// dispatch.
///
/// Arguments are taken from the positional list and cast to the expected
/// shape, so the caller must pass them in the order the original method
/// declared them.
///
/// ### Contract and invariants
/// - Every recognized method name maps to exactly one method on [simple].
/// - Only the first positional argument is consumed; extras are ignored.
/// - Unrecognized names never throw here; they return the sentinel.
/// {@endtemplate}
abstract final class _DispatchingCrudRepository {
  /// {@template jetleaf_data_dispatching_crud_repository_simple}
  /// The repository that performs the actual data access.
  ///
  /// [SimpleJetleafRepository] is the concrete entity repository: it owns the
  /// metadata, client, dialect, converters and auditor wiring, and implements
  /// the full CRUD, paging and batch contract. Every branch of [dispatchCrud]
  /// is one call on this object.
  /// {@endtemplate}
  final SimpleJetleafRepository<dynamic, Object?> simple;

  /// {@template jetleaf_data_dispatching_crud_repository_constructor}
  /// Creates a dispatcher over [simple].
  ///
  /// ### Parameters
  /// - [simple]: the entity repository shared with the rest of the proxy.
  /// {@endtemplate}
  const _DispatchingCrudRepository({required this.simple});

  /// {@template jetleaf_data_dispatching_crud_repository_dispatch_crud}
  /// Dispatches one CRUD call by method [name].
  ///
  /// ### Parameters
  /// - [name]: the invoked method's simple name.
  /// - [positional]: its positional arguments, in declaration order.
  ///
  /// ### Returns
  /// The simple repository's result, or [_NotHandled.instance] when [name] is
  /// not a CRUD operation.
  ///
  /// ### Behavior
  /// - Only the first positional argument is used; extra arguments are
  ///   ignored.
  /// - Arguments are cast to the expected shape (`Object`, `Iterable`), so a
  ///   wrong call throws a cast error.
  /// - `deleteAll` deletes every entity when no argument is given, and the
  ///   supplied collection otherwise.
  /// - `deleteAllInBatch` and `deleteInBatch` are the same operation, as are
  ///   `getCount` and `count`.
  ///
  /// ### Notes
  /// The switch is the only place CRUD method names are mapped to [simple];
  /// adding a repository operation means adding a case here.
  /// {@endtemplate}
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
}