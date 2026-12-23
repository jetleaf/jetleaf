---
title: Projections and fragments
description: "Return DTO and interface projections, select one per call, and compose custom repository fragments."
---

# Projections and fragments

A repository method does not have to return the whole entity. Projections shape
the result, and fragments add behavior from another class. Both are resolved by
the generated repository, so they are declarative-repository features.

## Projection kinds

| Kind | Declared as | Selected |
| --- | --- | --- |
| DTO projection | A class with a constructor | Statically from the return type |
| Interface projection | An interface with getters | Statically from the return type |
| Dynamic projection | A `Class` or `Type` parameter | Per call |

A hand-written repository or the dynamic proxy maps declared-query returns to
entities instead, except for count, exists, scalar (first column) and void.

## DTO projections

```dart title="lib/user_summary.dart"
class UserSummary {
  final String? email;
  final String? name;

  const UserSummary(this.email, this.name);
}
```

```dart title="lib/user_repository.dart"
Future<UserSummary> getByAge(int age);
Future<List<UserSummary>> findByAgeLessThan(int age);
```

The generated implementation queries the entity and calls
`UserSummary(entity.email, entity.name)`. Constructor parameter names must match
entity properties; named parameters are supported. A parameter with no matching
property fails at build time or yields a wrong value, so check the names.

Projections are built in Dart from hydrated entities. They do not change the SQL
projection list; the entity is still read.

## Interface projections

```dart title="lib/user_view.dart"
abstract interface class UserView {
  String? get email;
  String? get name;
}
```

```dart title="lib/user_repository.dart"
Future<UserView> getById(int id);
Future<Page<UserView>> findByAgeIsNotNull(Pageable pageable);
```

The generator emits a wrapper that implements the interface and forwards each
getter to the entity. Only getters are allowed: an interface with setters or
state is not a projection.

## Dynamic projections

A projection parameter typed `Class` or `Type` chooses the projection per call:

```dart title="lib/user_repository.dart"
Future<T> findByName<T>(String name, Class<T> projection);
```

`DynamicProjection.resolve(method, orderedArguments)` enforces:

- exactly one parameter may be a projection parameter;
- the argument must be a `Class` or a `Type`, not `dynamic`;
- a `Type` is resolved through the runtime registry, or `DynamicProjectionException`
  is thrown;
- the projection argument is removed with `withoutArgument` before the remaining
  values are bound to the predicate.

`hasProjectionParameter(method)` checks structurally whether a method declares
one, and `getParameterIndex()`, `getParameterName()` and `getProjectionType()`
expose the resolved selection.

`DynamicProjection.project(entity, metadata)` maps one entity:

1. If the projection type is assignable from the entity type (the entity, a
   supertype, or an implemented interface), the entity is returned as is.
2. An interface the entity does not implement is rejected.
3. A concrete projection is built from its unnamed constructor; each parameter
   is matched by name to an entity property.
4. A property is read through `EntityMetadata.readAttribute` when it is a mapped
   column (which understands embedded paths), then through a reflective field,
   then a method.

Failures throw `DynamicProjectionException` with a message and, where known,
`getProjectionType()`. Page and slice results cannot be dynamically projected:
the paged container's element type is fixed at construction. Return a list and
build the page yourself instead.

## Fragments

A fragment lets a repository inherit behavior implemented elsewhere:

```dart title="lib/user_search_fragment.dart"
import 'user.dart';

abstract interface class UserSearchFragment {
  Future<List<User>> searchByDomain(String domain);
}

@Component()
class UserSearchFragmentImpl implements UserSearchFragment {
  UserSearchFragmentImpl(this._client);

  final DatabaseClient _client;

  @override
  Future<List<User>> searchByDomain(String domain) async => [];
}
```

```dart title="lib/user_repository.dart"
@Repository('userRepository')
abstract interface class UserRepository
    extends JetleafRepository<User, int>
    implements UserSearchFragment {
  Future<User?> findByEmail(String email);
}
```

Conventions:

- the interface is `<Name>Fragment`;
- the implementation is `<Name>FragmentImpl`;
- both live in the same library;
- the implementation is a pod (for example `@Component()`), so its own
  dependencies are injected.

The generated repository receives the implementation through its constructor
and delegates fragment methods. Fragment methods take precedence over a derived
query with the same name.

`RepositoryFragments` holds the implementations:

| Member | Purpose |
| --- | --- |
| `getImplementations()` | The registered fragment objects. |
| `isEmpty()` | Whether there are none. |
| `handles(memberName)` | Whether any implementation declares a member. |
| `invoke(memberName, positional, [named])` | Calls the first implementation that declares it, or throws `UnsupportedOperationException`. |

`invoke` performs reflective method lookup on the implementation and converts
named `Symbol`s to parameter names.

## Marker types

| Marker | Members | Purpose |
| --- | --- | --- |
| `Persistable<T>` | `isNew()`, `getId()` | An entity that can decide insert versus update even with an assigned id. |
| `Streamable<T>` | `filter`, `toList`, `toSet`, `stream`, `iterator`, `length`, `isEmpty`, `isNotEmpty`, `get`, `first`, `single`, `and` | A lazy collection wrapper. |
| `Window<T>` | `getContent()`, `getPosition()`, `hasNext()`, `isEmpty`, `iterator`, `stream`, `size` | A batch with position. |

`Streamable.of(values)` and `Streamable.empty()` are the factories;
`Window.from(content, {position, hasNext})` builds a window.

A repository can return `Streamable<T>` or `Window<T>` instead of a plain
collection when the caller benefits from those operations.

## Repository definition markers

| Annotation | Purpose |
| --- | --- |
| `@NoRepositoryPod()` | Registers no pod for the repository, for contracts implemented elsewhere. Useful for a base contract shared by several repositories. |
| `@RepositoryDefinition(domainType, idType)` | Declares the entity and id types without a generic supertype. Both arguments are positional. |

```dart
@NoRepositoryPod()
abstract class BaseAppRepository<T, ID> extends JetleafRepository<T, ID> {
  Future<List<T>> findTop10ByOrderByIdDesc();
}

@Repository()
abstract class AppUserRepository extends BaseAppRepository<AppUser, String> {}

@RepositoryDefinition(AppProfile, String)
abstract class ProfileReader {
  Future<AppProfile?> findByBioContaining(String value);
}
```

## A complete application

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/user.dart"
@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', unique: true)
  String email = '';

  String? name;
  int? age;

  User();
}

class UserSummary {
  final String? email;
  final String? name;

  const UserSummary(this.email, this.name);
}

abstract interface class UserView {
  String? get email;
  String? get name;
}

@Repository()
abstract class UserRepository extends JetleafRepository<User, String>
    implements UserSearchFragment {
  Future<UserSummary> getById(String id);
  Future<UserView> findByEmail(String email);
  Future<T> findByName<T>(String name, Class<T> projection);
}
```

```dart title="lib/user_search_fragment.dart"
import 'package:jetleaf/jetleaf.dart';

import './user.dart';

abstract interface class UserSearchFragment {
  Future<List<User>> searchByDomain(String domain);
}

@Component()
class UserSearchFragmentImpl implements UserSearchFragment {
  @override
  Future<List<User>> searchByDomain(String domain) async => [];
}
```

```dart title="lib/user_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './user.dart';

@Service()
class UserService {
  UserService(this._users);

  final UserRepository _users;

  Future<UserSummary> summary(String id) => _users.getById(id);

  Future<UserView> view(String email) => _users.findByEmail(email);

  Future<UserSummary> summaryByName(String name) =>
      _users.findByName(name, Class<UserSummary>());

  Future<List<User>> search(String domain) => _users.searchByDomain(domain);
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/user_service.dart';

@JetleafApplicationStarter()
class ProjectionApplication implements CommandLineRunner {
  ProjectionApplication(this._users);

  final UserService _users;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final summary = await _users.summary('1');
    print('${summary.email} ${summary.name}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    ProjectionApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

The `DataConfig` with the client, dialect and pool is the one in
[Data overview](./overview.md).

## Interactions

| Feature | Interaction |
| --- | --- |
| Paging | `Page<UserView>` works statically; dynamic projection of a page is rejected. |
| Derived queries | Projections apply to derived and declared methods alike. |
| Fragments | Fragment methods win over a derived query with the same name. |
| Persistence context | Projections are built from the hydrated entity inside the same read. |
| Reactive repositories | Projections are a generated-repository feature, not part of the reactive contracts. |

## Caveats

- Projections are generated. Hand-written repositories and the dynamic proxy
  do not apply them.
- Interface projections cannot declare setters or default state.
- Dynamic projection cannot produce a `Page` or `Slice`.
- A projection constructor reads properties by name; embedded paths work only
  when the property is a mapped column.
- A fragment implementation must be a pod; an unregistered one is not injected.
- `@NoRepositoryPod` suppresses the pod, so injecting that contract fails by
  design.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| `DynamicProjectionException` | Two projection parameters, a `dynamic` type, or a missing argument | Declare exactly one `Class`/`Type` parameter and pass it |
| Projection fields are null | Constructor names do not match entity properties | Rename the parameters |
| Fragment method is never called | The implementation is not a pod, or the interface is not implemented by the repository | Register it and add `implements` |
| Derived query shadows a fragment | The precedence is the opposite of what you assumed | Rename one of them |
| Paged dynamic projection throws | Paged element type is fixed | Return a list and build the page |
| `@RepositoryDefinition` fails to compile | Named arguments were used | Pass both types positionally |
