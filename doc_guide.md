# Jetleaf Dart documentation guide

Rules for writing and editing dartdoc comments in this repository. They come from
the review feedback on the documentation audits and apply to every source file
under `lib/`.

## 1. Scope: document exactly what was requested

- Document only the file or members the task names. If it lists members, touch
  only those.
- If it names a file, cover that file's members that are not overrides.
- Do not improve neighbouring files, rename things, or reformat code "while you
  are there". An unrelated change is a defect, not a bonus.
- If something looks wrong in another file, report it; do not edit it.

## 2. Never document overridden methods

`@override` members are documented once, on the contract that declares them.
Repeating the doc on every implementation adds noise and drifts out of sync.

- Leave `@override` members without a doc comment.
- This includes `equalizedProperties`, `toString`, `hashCode`, `==`, and the
  `@override` members of repository and dialect implementations.
- The only exception is an explicit request to document a specific override.

## 3. Depth: match the house standard

Before writing, read a well-documented neighbour (`paging/pageable.dart`,
`repository/executor/repository_executor.dart`,
`core/annotations/others.dart`) and match its density.

Every member doc answers, where applicable:

- **What is it?** The concept behind the name, not the signature repeated.
- **Why does it exist?** Its role in the flow or the problem it solves.
- **How is it used?** Who calls it, when, and with what.
- **Parameters / returns / throws.**
- **Defaults, edge cases and limitations.**
- **What is it related to?** Cross-references.

A doc that only restates the signature is not documentation:

```dart
// Not acceptable - it says nothing the signature did not.
/// Returns the [EntityMetadata] for the proxied entity.
EntityMetadata<dynamic> getMetadata() => metadata;
```

```dart
// Acceptable - it explains the concept and its use.
/// Returns the [EntityMetadata] for the proxied entity.
///
/// Entity metadata is the mapped description of one `@Entity`: its table
/// name, columns and their property mapping, id/version/auditing columns,
/// relationships, indexes and the insert/update/select column sets. The
/// dialect renders statements from it, and the row mapper uses it to rebuild
/// entity instances.
///
/// ### Returns
/// The same metadata the backing repository uses.
///
/// ### See Also
/// - [EntityRowMapper]
/// - [DatabaseDialect]
EntityMetadata<dynamic> getMetadata() => metadata;
```

## 4. Structure and sections

Class and type docs start with a one-line summary, then prose, then sections.
Members use the sections that apply:

| Section | Use for |
| --- | --- |
| `### Parameters` | Each argument, its type and meaning. |
| `### Returns` | What comes back, including `null` cases. |
| `### Throws` | Each exception and when it is raised. |
| `### Behavior` | Side effects, ordering, caching, fallbacks. |
| `### Example` | A short, accurate usage snippet. |
| `### Contract and invariants` | What implementers and callers may rely on. |
| `### Notes` | Caveats, surprising defaults, current limitations. |
| `### See Also` | Related types and members. |
| `### Type parameters` | A table of `T`, `ID`, `S`, and so on. |

Tables compare options, defaults or mappings. They do not carry prose that
belongs in a paragraph.

## 5. Templates and macros

Use `{@template snake_case_name}` / `{@endtemplate}` for shared blocks and
`{@macro snake_case_name}` to reuse them. Template names must be unique in the
package.

Every documented type and member gets its own template block, named uniquely -
prefix it with the file and member, for example
`jetleaf_sql_migration_history_repository_record_applied`. The block holds the
full documentation: overview, contract and invariants, parameters, returns,
throws, behavior, notes, example and see-also, as they apply. A member whose
doc is a single sentence is not finished.

`{@macro}` is only for genuine repetition, such as an alias or a concept shared
by several members.

Alias methods use a template on the canonical method and a macro on the alias:

```dart
/// {@template jl_delete_all_in_batch}
/// Deletes [entities] in one batch statement.
///
/// ...full explanation...
/// {@endtemplate}
Future<void> deleteAllInBatch(Iterable<T> entities) => ...;

/// Alias of [deleteAllInBatch].
///
/// {@macro jl_delete_all_in_batch}
Future<void> deleteInBatch(Iterable<T> entities) => deleteAllInBatch(entities);
```

## 6. Accuracy

- Verify every claim against the source. Do not invent behaviour, defaults or
  APIs.
- If the implementation behaves surprisingly (an inverted check, a silent
  fallback, an ignored flag), document what it actually does and say so. Do not
  describe the intended behaviour as if it were real.
- Examples must use real names and compile as written. Add `await` where the
  API returns a `Future`, use real constructors (`@Pod(value: 'x')`, not
  `@Pod('x')`), and do not call members that do not exist.
- Prefer describing the concrete implementation when the contract is abstract
  (`SimpleJetleafRepository` ignores `ttl` on `@Cacheable`).

## 7. Language

- English, present tense, active voice.
- Second person ("you") in documentation pages; neutral third person in source
  dartdoc is acceptable but stay consistent within a file.
- No marketing adjectives: not "flagship", "powerful", "seamless", "blazing".
- Never "simply", "just" or "obviously".
- Define jargon on first use.
- Do not compare Jetleaf with Spring, JPA or other frameworks in Jetleaf docs.
  Describe Jetleaf on its own terms.
- Use Jetleaf's vocabulary: `Pod`, `pod`, `Pods`, `pods` (and `POD`/`PODS` for
  constants). Never write `bean` in any casing, including in examples or when
  describing the security expression syntax - it uses `@pod` references.

## 8. Member kinds

- **Enums**: document the type and every value. Say what the value means and how
  it is classified.
- **Fields**: say what is stored, when it is null, its default, and who reads it.
- **Constructors**: never leave one undocumented. When its doc adds nothing
  beyond the type, reference the type's template with
  `{@macro <type_template>}`. Give it its own `{@template ...}` block only when
  it has a distinct contract (different parameters, defaults or behaviour), and
  let aliases reference that template with `{@macro}`.
- **Factories**: parameters, return value and which state you get.
- **Getters**: what they expose and how it differs from the nearest alternative
  (`getClient` vs `getEffectiveClient`).
- **Private helpers**: document the resolution steps, the errors and the
  assumptions; they are read by maintainers.
- **`CLASS` handles**: one line is the house minimum, but explain what a
  `Class` descriptor is and how the handle is used when the surrounding docs do.

## 9. File mechanics

- Change comments only. Logic, imports and formatting stay byte-identical.
- Keep the license banner.
- Do not add a `library` directive.
- Preserve the file's EOF convention. When the task requires no trailing
  newline, verify the last byte (`tail -c 1 file | xxd` should show `7d` for a
  closing brace).
- Use the `edit` tool for targeted changes. If you script a bulk change, verify
  the replacement semantics first and make the script fail loudly on a
  non-unique match.

## 10. Verification checklist

Before reporting a file as done:

1. `dart analyze <file>` reports no issues.
2. The diff contains only `///` lines:
   `git diff -U0 -- <file> | grep '^[+-]' | grep -v '^[+-]///'` shows nothing
   else.
3. The last byte matches the required EOF convention.
4. No forbidden framework references (`spring`, `jpa`).
5. No orphan doc blocks (a doc block separated from its declaration).
6. No `@override` member has a doc comment, unless requested.
7. Every `[reference]` points at a symbol that exists.

## 11. Documentation pages

The Docusaurus pages under `builder/home/docs/` follow
`builder/home/DOCS_AUTHORING.md`: front matter with `title` and `description`,
one H1, second person, relative links ending in `.md`, no "Summary" or "Next
steps" sections, and every API name checked against the source.