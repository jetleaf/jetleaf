# Jetleaf documentation authoring plan

This document defines the structure and the rules for writing the Jetleaf
documentation. It is a working plan, not a published page. Once validated, the
pages are written one by one against it.

## Sources studied

- `docs.flutter.dev` (Flutter documentation)
- `dart.dev/docs` (Dart documentation)

Both are concept-led and example-driven. They explain an idea before naming an
API, keep prose in the second person, separate reference material from guides,
and use code that a reader can run.

## Information architecture

`guides/` is removed. Hands-on recipes live in `cookbook/`.

```text
docs/
├── intro.md
├── getting-started/
│   ├── installation.md
│   ├── first-application.md
│   ├── project-structure.md
│   ├── cli.md
│   └── workspaces.md
├── core-concepts/
│   ├── application-context.md
│   ├── dependency-injection.md
│   ├── components-and-scanning.md
│   ├── configuration.md
│   ├── lifecycle.md
│   ├── events.md
│   ├── aot.md
│   ├── hot-reload.md
│   └── logging.md
├── application-types/
│   ├── overview.md
│   ├── web.md
│   ├── cli.md
│   ├── workers-and-batch.md
│   └── serverless.md
├── web/
│   ├── overview.md
│   ├── controllers.md
│   ├── request-handling.md
│   ├── responses.md
│   ├── middleware.md
│   ├── error-handling.md
│   ├── rest-client.md
│   ├── views-and-templates.md
│   └── multipart.md
├── data/
│   ├── overview.md
│   ├── entities.md
│   ├── repositories.md
│   ├── queries.md
│   ├── transactions.md
│   ├── migrations.md
│   ├── dialects.md
│   └── mongodb.md
├── security/
│   ├── overview.md
│   ├── authentication.md
│   ├── jwt.md
│   ├── oauth2-oidc.md
│   ├── authorization.md
│   ├── method-security.md
│   └── passwords.md
├── ecosystem/
│   ├── index.md
│   ├── validation.md
│   ├── scheduling.md
│   ├── retry.md
│   ├── caching.md
│   ├── rate-limiting.md
│   ├── monitoring.md
│   └── dart-and-flutter.md
├── jetson/
│   ├── overview.md
│   ├── object-mapper.md
│   ├── annotations.md
│   ├── naming-strategies.md
│   ├── custom-serializers.md
│   └── xml-and-yaml.md
├── jtl/
│   ├── overview.md
│   ├── template-syntax.md
│   ├── control-flow.md
│   ├── filters.md
│   ├── views.md
│   └── standalone-rendering.md
├── tooling/
│   ├── jl-cli.md
│   ├── proxy-generation.md
│   └── project-builder.md
├── deployment/
│   ├── configuration.md
│   ├── containers.md
│   ├── cloud.md
│   ├── health-checks.md
│   ├── logging.md
│   └── performance.md
├── cookbook/
│   ├── index.md
│   ├── http/
│   │   ├── file-uploads.md
│   │   ├── cors-csrf.md
│   │   └── rest-client.md
│   ├── data/
│   │   ├── transactions.md
│   │   ├── pagination.md
│   │   └── migrations.md
│   ├── security/
│   │   ├── jwt-login.md
│   │   └── method-security.md
│   ├── testing/
│   │   ├── unit-tests.md
│   │   └── http-tests.md
│   └── deployment/
│       ├── docker.md
│       └── health-checks.md
└── reference/
    ├── annotations.md
    ├── configuration-properties.md
    ├── cli.md
    ├── architecture.md
    ├── glossary.md
    └── release-notes.md
```

## Navigation

Sidebar order:

1. Getting Started
2. Core Concepts
3. Application Types
4. Web
5. Data
6. Security
7. Ecosystem
8. Jetson
9. JTL
10. Tooling
11. Deployment
12. Cookbook
13. Reference

Every section landing page is the first page of its category. Every page has a
previous and next page through the sidebar.

## Page types

Every page is one of these, and the type decides its shape.

| Type | Purpose | Example |
| --- | --- | --- |
| Concept | Explain how something works | `core-concepts/aot.md` |
| How-to | Show the steps for one task | `web/error-handling.md` |
| Cookbook recipe | Solve one concrete problem | `cookbook/http/file-uploads.md` |
| Reference | Exhaustive list or lookup | `reference/annotations.md` |
| Tutorial | Build something end to end | `getting-started/first-application.md` |

Do not mix types. A concept page is not a reference dump, and a recipe is not
an explanation of the whole subsystem.

## Page template

```md
---
title: Sentence-case title
description: One sentence, 120 characters or fewer.
sidebar_position: 3
---

# Title

One or two sentences: what this page is and who it is for.

## Body

...
```

Pages never include "What you will learn", "Prerequisites", "Next steps" or an
edit link. The intro does that job.

## Writing rules

### Voice

- Second person: "you", not "we" or "the developer".
- Present tense and active voice.
- Short sentences. One idea per paragraph.
- State the behavior, then the reason, then the caveat.
- Do not sell. No "powerful", "seamless", "blazing", "revolutionary" or "easily".
- Define jargon on first use in a page, or link to the glossary.
- Never say "simply", "just" or "obviously". If it were obvious, the page would
  not exist.

### Structure

- One H1 per page, matching the title.
- H2 for the main steps or ideas, H3 only for subdivisions inside one H2.
- Put the most important thing first.
- Prefer a short list or table over a long paragraph.
- Every section ends with a result the reader can check, when the section
  contains an action.
- Every page ends with next links.

### Code examples

- Every code block is rendered with `CodeWindow`.
- Every example is complete enough to reason about: imports, class, method and
  the call that uses it.
- Use a real file name in the window header, such as `lib/user_repository.dart`.
- If an example is illustrative and cannot compile, say so immediately before
  it and explain what is omitted.
- Show expected output after the example when output matters.
- Keep lines under 80 characters where possible.
- Never invent an API. Verify names against the source in the repository.
- Prefer one running example per page over five unrelated snippets.
- Write Jetleaf code, not generic Dart. An application entry point declares
  `@JetleafApplicationStarter()` on an application class and calls
  `JetleafApplication.run(Application(), args)`; configuration declares
  `@Configuration()` with `@Pod()` methods; components declare `@Service()` or
  `@Component()` and receive collaborators through constructor injection.
  A bare `main()` that hand-constructs framework objects is not a Jetleaf
  example.
- Never invent a Jetleaf type to make an example compile. If a page-local
  helper is unavoidable, name it so it cannot be mistaken for framework API and
  say immediately that it is not part of Jetleaf.
- Put each example in the section it explains. Do not collect the Jetleaf
  examples into one "How Jetleaf provides this" appendix at the end of the
  page; interleave them the way the Data pages do.

### CodeWindow rule

All code in published documentation is displayed through
`CodeWindow` (`src/components/CodeWindow.tsx`). A bare fenced block is not
allowed in the final output.

In MDX pages, import the component and pass the code string:

```mdx
import CodeWindow from '@site/src/components/CodeWindow';

<CodeWindow code={snippet} filename="lib/main.dart" />
```

For plain Markdown pages, the docs theme must map fenced blocks to
`CodeWindow` before publishing. Every fence must declare a language, and a file
name whenever the code belongs to a file.

### Terminology

- **pod**: an object managed by the container.
- **context**: the `ApplicationContext`, which owns the container, environment,
  events and lifecycle.
- **AOT**: ahead-of-time compilation of Dart to a native executable.
- **proxy**: the generated wrapper that applies method advice.
- **dialect**: the database-specific part of `jetleaf_data`.

Use the term, do not synonym-shift. Jetleaf never calls a container-managed
object a "bean"; write Pod, pod, Pods, pods, POD or PODS.

### Links

- Internal links are relative and end in the file extension, e.g.
  `[Transactions](../data/transactions.md)`.
- Link text describes the destination. Never "click here".
- A page links to the concept it depends on and to the reference for every API
  it introduces.
- External links are allowed in cookbook and reference pages, not as a
  substitute for Jetleaf docs.

### Admonitions

Use at most two per page.

- `:::note` for a clarification.
- `:::tip` for a shortcut or better approach.
- `:::warning` for behavior that can lose data or break production.
- `:::caution` for a mistake that is easy to make.

### Tables and diagrams

- Tables compare options, defaults or mappings. They do not carry prose.
- Mermaid diagrams are for flows and relationships. Keep them under ten nodes.
- Every diagram has a one-line caption explaining what it shows.

### Images and artwork

- Alt text is required and describes the content, not the file name.
- Artwork supports a point, it does not replace it.

## File and front matter rules

- File names are kebab-case: `error-handling.md`, not `errorHandling.md`.
- Directories are lowercase nouns.
- Front matter always has `title` and `description`.
- `sidebar_position` is set when the order inside a category is not alphabetical.
- No `slug` unless the URL must differ from the path.

## Cookbook rules

A cookbook recipe:

1. States the problem in one sentence.
2. Lists what you need.
3. Shows the smallest complete solution.
4. Explains why it works.
5. Shows one variation.
6. Links to the relevant concept and reference pages.

Recipes are not tutorials. If the reader has to build a whole project, it is a
tutorial and belongs elsewhere.

## Accuracy and testing

- Every API name, property and default is checked against the source.
- Every code sample that can run is compiled or tested before publishing.
- If it cannot be tested, say why in the pull request, not in the page.
- Behavior that differs by database, platform or application type is stated
  explicitly.

## Review checklist

Before a page is merged:

- [ ] The page type is clear and the structure matches it.
- [ ] The intro says what the page is and who it is for.
- [ ] Terms are defined or linked on first use.
- [ ] Every code block uses CodeWindow with a file name.
- [ ] Every API exists in the source.
- [ ] Examples include imports and the surrounding class.
- [ ] Expected output is shown where it matters.
- [ ] No marketing adjectives, no "simply" or "just".
- [ ] Internal links resolve.
- [ ] The page has no placeholders.
- [ ] The page has no Summary, Next steps, Prerequisites or edit link.
- [ ] Length follows the topic, not a template.

## Validation gate

This plan is validated before writing starts. After validation:

1. Create the directory tree.
2. Write the Web section first.
3. Review one complete page with the user before writing the rest of the section.
4. Continue section by section.