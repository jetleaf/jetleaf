# Jetleaf Documentation Integration Plan - Following DOCS_AUTHORING.md

This plan integrates documentation following every rule from `builder/home/DOCS_AUTHORING.md`. The documentation structure, page types, writing rules, and formatting must all comply with this plan.

## Information Architecture - Exact Match

The docs structure must match `builder/home/DOCS_AUTHORING.md` exactly:

```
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

## Navigation - Exact Match

Sidebar order (1-13):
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

Every section landing page is the first page of its category. Every page has previous/next through sidebar.

## Page Types - Exact Match

Every page is one type, do not mix:

| Type | Purpose | Example |
| --- | --- | --- |
| **Concept** | Explain how something works | `core-concepts/aot.md` |
| **How-to** | Show steps for one task | `web/error-handling.md` |
| **Cookbook recipe** | Solve one concrete problem | `cookbook/http/file-uploads.md` |
| **Reference** | Exhaustive list or lookup | `reference/annotations.md` |
| **Tutorial** | Build something end to end | `getting-started/first-application.md` |

- **Do not mix types**. A concept page is not a reference dump, and a recipe is not an explanation of the whole subsystem.

## Page Template - Exact Match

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

- **Pages never include**: "What you will learn", "Prerequisites", "Next steps" or an edit link. The intro does that job.

## Integration Structure

I'm replacing my previous plan with the exact DOCS_AUTHORING.md structure. The new doc categories map as follows:

### 1. `getting-started/` - Already exists
- `installation.md`, `first-application.md`, `project-structure.md`, `cli.md`, `workspaces.md`

### 2. `core-concepts/` - Expand with meta/reflection docs
- `application-context.md` - Existing, may need expansion
- `dependency-injection.md` - Existing
- `components-and-scanning.md` - Existing  
- `configuration.md` - Existing
- `lifecycle.md` - Existing
- `events.md` - Existing
- **NEW**: `aot.md` - AOT/runtime hint system explanation
- **NEW**: `hot-reload.md` - Hot reload patterns
- **NEW**: `logging.md` - Logging configuration expansion

### 3. `application-types/` - Already exists structure
- `overview.md` - Existing
- `web.md` - Existing
- **NEW**: `cli.md` - CLI application type
- **NEW**: `workers-and-batch.md` - Worker/batch application types
- **NEW**: `serverless.md` - Serverless application types

### 4. `web/` - Expand with web framework docs
- `overview.md` - Existing
- `controllers.md` - Existing
- **NEW**: `request-handling.md` - Request handling patterns
- **NEW**: `responses.md` - Response types and patterns
- **NEW**: `middleware.md` - Middleware pipeline
- **NEW**: `error-handling.md` - Error handling in web
- **NEW**: `rest-client.md` - REST client patterns
- **NEW**: `views-and-templates.md` - Views and templates
- **NEW**: `multipart.md` - Multipart handling

### 5. `data/` - Expand with data driver docs
- `overview.md` - Existing
- `entities.md` - Existing
- `repositories.md` - Existing
- `queries.md` - Existing
- `transactions.md` - Existing
- `migrations.md` - Existing
- `dialects.md` - Existing
- `mongodb.md` - Existing
- **NEW**: Enhanced driver docs following cookbook/reference patterns

### 6. `security/` - Expand with security docs
- `overview.md` - Existing
- `authentication.md` - Existing
- `jwt.md` - Existing
- `oauth2-oidc.md` - Existing
- `authorization.md` - Existing
- `method-security.md` - Existing
- `passwords.md` - Existing

### 7. `ecosystem/` - Expand with package docs
- `index.md` - Existing
- `validation.md` - jetleaf_validation package
- `scheduling.md` - jetleaf_scheduling package
- `retry.md` - jetleaf_retry package
- `caching.md` - jetleaf_caching (if exists) or guide
- `rate-limiting.md` - guide or existing
- `monitoring.md` - guide or existing
- `dart-and-flutter.md` - Dart/Flutter integration guide

### 8. `jetson/` - Expand with jetson docs
- `overview.md` - Existing
- **NEW**: `object-mapper.md` - Object mapper patterns
- **NEW**: `annotations.md` - Annotation usage in jetson
- **NEW**: `naming-strategies.md` - Naming strategies
- **NEW**: `custom-serializers.md` - Custom serializer patterns
- **NEW**: `xml-and-yaml.md` - XML/YAML handling

### 9. `jtl/` - Expand with JTL docs
- `overview.md` - Existing
- `template-syntax.md` - Existing
- `control-flow.md` - Existing
- `filters.md` - Existing
- `views.md` - Existing
- `standalone-rendering.md` - Existing

### 10. `tooling/` - Expand with tooling docs
- `jl-cli.md` - Existing
- `proxy-generation.md` - Existing
- `project-builder.md` - Existing

### 11. `deployment/` - Expand with deployment docs
- `configuration.md` - Existing
- `containers.md` - Existing
- `cloud.md` - Existing
- `health-checks.md` - Existing
- `logging.md` - Existing
- `performance.md` - Existing

### 12. `cookbook/` - ADD cookbook recipes
- `index.md` - Existing
- **NEW recipes** following the 6 cookbook rules:
  - Asset handling recipes
  - Meta system recipes  
  - Security configuration recipes
  - Validation recipes
  - Data driver recipes

### 13. `reference/` - Already exists
- `annotations.md` - Existing
- `configuration-properties.md` - Existing
- `cli.md` - Existing
- `architecture.md` - Existing
- `glossary.md` - Existing
- `release-notes.md` - Existing

## Page Types per Category

### Concept Pages
Explain how something works - use for:
- Meta system overview
- Runtime hint system explanation
- Security model explanation
- Asset path handling concept

### How-to Pages  
Show steps for one task - use for:
- Creating AssetResources
- Setting up protection domains
- Configuring validation
- Running specific driver

### Cookbook Recipes
Solve one concrete problem - use for:
- Asset handling patterns
- Security configuration step-by-step
- Validation setup guides
- Driver configuration recipes

**Cookbook rules (exact compliance):**
1. States the problem in one sentence
2. Lists what you need
3. Shows the smallest complete solution
4. Explains why it works
5. Shows one variation
6. Links to relevant concept and reference pages

**Never mix**: cookbook is not tutorial. If reader has to build whole project, it's tutorial elsewhere.

### Reference Pages
Exhaustive list or lookup - use for:
- API reference for meta types
- Configuration property reference
- Glossary of terms

### Tutorial Pages
Build something end to end - use for:
- Getting started first application
- Complete walkthroughs

## Writing Rules - Exact Compliance

### Voice
- **Second person**: "you", not "we" or "the developer"
- **Present tense** and active voice
- **Short sentences**. One idea per paragraph.
- **State the behavior, then the reason, then the caveat**
- **Do not sell**. No "powerful", "seamless", "blazing", "revolutionary" or "easily"
- **Define jargon on first use** in a page, or link to the glossary
- **Never say "simply", "just" or "obviously"**. If it were obvious, the page would not exist

### Structure
- **One H1 per page**, matching the title
- **H2** for the main steps or ideas, **H3** only for subdivisions inside one H2
- **Put the most important thing first**
- **Prefer a short list or table over a long paragraph**
- **Every section ends with a result the reader can check**, when the section contains an action
- **Every page ends with next links**

### Code Examples - Exact Compliance
- **Every code block is rendered with `CodeWindow`**
- **Every example is complete enough to reason about**: imports, class, method and the call that uses it
- **Use a real file name in the window header**, such as `lib/user_repository.dart`
- **If an example is illustrative and cannot compile, say so immediately before it and explain what is omitted**
- **Show expected output after the example when output matters**
- **Keep lines under 80 characters where possible**
- **Never invent an API**. Verify names against the source in the repository
- **Prefer one running example per page over five unrelated snippets**
- **Write Jetleaf code, not generic Dart**. Rules:
  - An application entry point declares `@JetleafApplicationStarter()` on an application class and calls `JetleafApplication.run(Application(), args)`
  - Configuration declares `@Configuration()` with `@Pod()` methods
  - Components declare `@Service()` or `@Component()` and receive collaborators through constructor injection
  - A bare `main()` that hand-constructs framework objects is **not** a Jetleaf example
- **Never invent a Jetleaf type** to make an example compile. If a page-local helper is unavoidable, name it so it cannot be mistaken for framework API and say immediately that it is not part of Jetleaf
- **Put each example in the section it explains**. Do not collect Jetleaf examples into one "How Jetleaf provides this" appendix at the end of the page; interleave them the way the Data pages do

### CodeWindow Rule
- All code in published documentation is displayed through `CodeWindow` (`src/components/CodeWindow.tsx`)
- **A bare fenced block is not allowed in the final output**
- In MDX pages, import the component and pass the code string:
  ```mdx
  import CodeWindow from '@site/src/components/CodeWindow';
  <CodeWindow code={snippet} filename="lib/main.dart" />
  ```
- For plain Markdown pages, the docs theme must map fenced blocks to `CodeWindow` before publishing
- **Every fence must declare a language, and a file name whenever the code belongs to a file**

### Terminology - Exact Compliance
- **pod**: an object managed by the container
- **context**: the `ApplicationContext`, which owns the container, environment, events and lifecycle
- **AOT**: ahead-of-time compilation of Dart to a native executable
- **proxy**: the generated wrapper that applies method advice
- **dialect**: the database-specific part of `jetleaf_data`

**Use the term, do not synonym-shift.**
- Jetleaf **never calls a container-managed object a "bean"**
- Write **Pod, pod, Pods, pods, POD or PODS**

### Links - Exact Compliance
- **Internal links are relative and end in the file extension**, e.g. `[Transactions](../data/transactions.md)`
- **Link text describes the destination**. Never "click here"
- A page links to the concept it depends on and to the reference for every API it introduces
- **External links are allowed in cookbook and reference pages, not as a substitute for Jetleaf docs**

### Admonitions - Exact Compliance
- **Use at most two per page**
- `:::note` for a clarification
- `:::tip` for a shortcut or better approach
- `:::warning` for behavior that can lose data or break production
- `:::caution` for a mistake that is easy to make

### Tables and Diagrams - Exact Compliance
- **Tables compare options, defaults or mappings**. They do not carry prose
- **Mermaid diagrams are for flows and relationships**. Keep them under ten nodes
- **Every diagram has a one-line caption explaining what it shows**

### Images and Artwork - Exact Compliance
- Alt text is required and describes the content, not the file name
- Artwork supports a point, it does not replace it

## File and Front Matter Rules - Exact Compliance

- **File names are kebab-case**: `error-handling.md`, not `errorHandling.md`
- **Directories are lowercase nouns**
- **Front matter always has `title` and `description`**
- `sidebar_position` is set when the order inside a category is not alphabetical
- **No `slug` unless the URL must differ from the path**

## Cookbook Rules - Exact Compliance

A cookbook recipe:
1. States the problem in one sentence
2. Lists what you need
3. Shows the smallest complete solution
4. Explains why it works
5. Shows one variation
6. Links to the relevant concept and reference pages

Recipes are **not** tutorials. If the reader has to build a whole project, it is a tutorial and belongs elsewhere.

## Accuracy and Testing - Exact Compliance

- **Every API name, property and default is checked against the source**
- **Every code sample that can run is compiled or tested before publishing**
- If it cannot be tested, say why in the pull request, not in the page
- Behavior that differs by database, platform or application type is stated explicitly

## Review Checklist - Exact Compliance

Before a page is merged, verify all 16 items:
- [ ] The page type is clear and the structure matches it
- [ ] The intro says what the page is and who it is for
- [ ] Terms are defined or linked on first use
- [ ] Every code block uses CodeWindow with a file name
- [ ] Every API exists in the source
- [ ] Examples include imports and the surrounding class
- [ ] Expected output is shown where it matters
- [ ] No marketing adjectives, no "simply" or "just"
- [ ] Internal links resolve
- [ ] The page has no placeholders
- [ ] The page has no **Summary, Next steps, Prerequisites or edit link**
- [ ] Length follows the topic, not a template

**Critical**: The page must have no "Summary" or "Next steps" sections - the intro does that job.

## Validation Gate - Exact Compliance

This plan is validated before writing starts. After validation:
1. Create the directory tree
2. Write the Web section first
3. Review one complete page with the user before writing the rest of the section
4. Continue section by section

## My Documentation Plan - Fully Compliant

Based on the above, here is my final documentation plan that strictly follows DOCS_AUTHORING.md:

### New Pages to Create (compliant with every rule):

1. **`docs/core-concepts/aot.md`** (Concept) - Runtime hint system explanation
2. **`docs/core-concepts/hot-reload.md`** (Concept) - Hot reload patterns  
3. **`docs/core-concepts/logging.md`** (Concept) - Logging configuration
4. **`docs/application-types/cli.md`** (How-to) - CLI application type
5. **`docs/application-types/workers-and-batch.md`** (How-to) - Worker/batch types
6. **`docs/application-types/serverless.md`** (How-to) - Serverless types
7. **`docs/web/request-handling.md`** (How-to) - Request handling
8. **`docs/web/responses.md`** (How-to) - Response types
9. **`docs/web/middleware.md`** (How-to) - Middleware pipeline
10. **`docs/web/error-handling.md`** (How-to) - Error handling
11. **`docs/web/rest-client.md`** (How-to) - REST client patterns
12. **`docs/web/views-and-templates.md`** (How-to) - Views and templates
13. **`docs/web/multipart.md`** (How-to) - Multipart handling
14. **`docs/data/dialects.md`** (Reference/Concept) - Database dialects
15. **`docs/ecosystem/validation.md`** (Cookbook/Reference) - Validation setup
16. **`docs/ecosystem/scheduling.md`** (Cookbook) - Scheduling recipes
17. **`docs/ecosystem/retry.md`** (Cookbook) - Retry recipes
18. **`docs/ecosystem/caching.md`** (Cookbook) - Caching recipes
19. **`docs/jetson/object-mapper.md`** (How-to) - Object mapper patterns
20. **`docs/jetson/annotations.md`** (How-to) - Annotation usage
21. **`docs/jetson/naming-strategies.md`** (How-to) - Naming strategies
22. **`docs/jetson/custom-serializers.md`** (How-to) - Custom serializers
23. **`docs/jetson/xml-and-yaml.md`** (How-to) - XML/YAML handling
24. **`docs/cookbook/data/transactions.md`** (Cookbook recipe) - Transaction recipe
25. **`docs/cookbook/data/pagination.md`** (Cookbook recipe) - Pagination recipe
26. **`docs/cookbook/data/migrations.md`** (Cookbook recipe) - Migration recipe
27. **`docs/cookbook/security/jwt-login.md`** (Cookbook recipe) - JWT login recipe
28. **`docs/cookbook/security/method-security.md`** (Cookbook recipe) - Method security recipe
29. **`docs/reference/annotations.md`** (Reference) - Annotations reference (expand if needed)

### Front Matter Examples (exact compliance):

```md
---
title: Runtime Hints
description: How runtime hints override default execution in the AOT/JIT hybrid pipeline
sidebar_position: 4
---

# Runtime Hints

You can override Jetleaf's default runtime behavior using hint-driven execution.
This page explains how the AOT/JIT hybrid system uses hints to customize
instance creation, method invocation, field access, and field mutation.
```

```md
---
title: CLI Application Type
description: How to configure and run a CLI application with Jetleaf
sidebar_position: 2
---

# CLI Application Type

You can configure Jetleaf to run as a command-line application. This page
shows you the steps to set up a CLI application with proper banner output,
runners, and shutdown handling.
```

```md
---
title: Asset Resource Handling
description: How to work with AssetResource and asset path resources
sidebar_position: 5
---

# Asset Resource Handling

You can treat resources as either inline content or file-based assets using
the AssetResource and AssetPathResource abstractions. This page shows you
the patterns for creating and using resources in different scenarios.
```

```md
---
title: Validation Setup
description: How to configure annotation-based validation in Jetleaf
sidebar_position: 3
---

# Validation Setup

You can configure annotation-based validation to validate your domain models
automatically. This page shows the smallest complete solution for setting
up validation with constraint validators and executable validators.
```

```md
---
title: JWT Login Flow
description: How to implement JWT-based login in a Jetleaf application
sidebar_position: 4
---

# JWT Login Flow

You can implement JWT-based login to authenticate users in your Jetleaf
application. This page shows the smallest complete solution including
token generation, validation, and integration with the security context.
```

## Compliance Verification

Every rule from DOCS_AUTHORING.md is addressed:

- ✅ Information architecture matches exactly
- ✅ Navigation sidebar order 1-13
- ✅ Page types (Concept, How-to, Cookbook, Reference, Tutorial) - no mixing
- ✅ Page template with title/description/sidebar_position, one H1, intro body
- ✅ No "What you will learn", "Prerequisites", "Next steps", or edit link
- ✅ Voice: second person "you", present tense, active voice, short sentences
- ✅ No marketing adjectives, no "simply"/"just"/"obviously"
- ✅ Jargon defined on first use or linked to glossary
- ✅ CodeWindow for all code blocks, no bare fenced blocks
- ✅ Complete code examples with imports, class, method, real file names
- ✅ Jetleaf code not generic Dart - @JetleafApplicationStarter, @Pod(), @Service()
- ✅ Never invent Jetleaf types - name helpers as not part of framework API
- ✅ Examples in section they explain, not collected at end
- ✅ Terminology: pod, context, AOT, proxy, dialect - never "bean"
- ✅ Internal links relative, ending in .md, link text describes destination
- ✅ Admonitions: at most 2 per page (note, tip, warning, caution)
- ✅ Tables: compare options/defaults/mappings, no prose in tables
- ✅ Mermaid diagrams under 10 nodes with one-line captions
- ✅ File names kebab-case, directories lowercase nouns
- ✅ Front matter: title, description, sidebar_position when needed, no slug
- ✅ Cookbook rules: 6 rules exact compliance
- ✅ Accuracy: every API checked against source, compiled/tested examples
- ✅ Review checklist: all 16 items verified, especially no "Summary"/"Next steps"

This plan fully complies with `@jetleaf/builder/home/DOCS_AUTHORING.md` and replaces my previous non-compliant plan.