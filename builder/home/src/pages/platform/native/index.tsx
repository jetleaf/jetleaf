import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

const entryCode = `
import 'package:jetleaf/jetleaf.dart';
import 'package:my_app/_jetleaf/main.dart';
import 'package:my_app/my_app.dart';

void main(List<String> args) async {
  await JetleafApplication.run(
    MyApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
}
`;

export default function PlatformNative() {
  return (
    <MarketingPage
      title="Native"
      description="How Jetleaf replaces dart:mirrors with analyzer-driven code generation, and what that changes in practice."
      eyebrow="Platform / Native"
      heading="Compile the framework away."
      lead="Dart native executables do not support dart:mirrors, and reflection defeats tree-shaking. Jetleaf moves that work into the build instead of avoiding dependency injection."
    >
      <PageSection title="The constraint">
        <p>
          A reflected container looks up classes by name, reads their
          annotations and calls constructors at runtime. The compiler cannot see
          which constructors will be called, so it must keep all of them. That
          is why reflection-heavy Dart binaries are large and why
          <code>dart compile exe</code> rejects <code>dart:mirrors</code>
          entirely.
        </p>
        <p>
          Avoiding reflection usually means writing factories by hand. Jetleaf
          takes a third path: it analyzes the source and writes the factories
          for you as ordinary Dart.
        </p>
      </PageSection>

      <PageSection title="The approach">
        <p>
          <code>jl build</code> reads the package with the Dart analyzer. For
          every declaration it can reach, it emits a registry entry: a
          constructor call, a field setter, a method invoker, an annotation
          record or a route. The generated entry point imports those registries
          and exposes one function, <code>registerGeneratedArtifacts</code>.
        </p>
        <p>
          At runtime the container consults the generated tables. There is no
          package scan and no lookup by string. A pod is created by calling the
          same function a hand-written factory would call.
        </p>
        <CodeWindow code={entryCode} filename="bin/main.dart" />
      </PageSection>

      <PageSection title="What changes in practice">
        <table>
          <thead>
            <tr>
              <th>Area</th>
              <th>Reflection-based container</th>
              <th>Jetleaf</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>Startup</td>
              <td>Scans the package graph and resolves names.</td>
              <td>Reads generated tables. No scan.</td>
            </tr>
            <tr>
              <td>Missing dependency</td>
              <td>Often found on the first request.</td>
              <td>Found during the build or context refresh.</td>
            </tr>
            <tr>
              <td>Binary size</td>
              <td>Metadata and every reflectable class stay.</td>
              <td>Only generated code that is reachable from your entry point.</td>
            </tr>
            <tr>
              <td>Dynamic loading</td>
              <td>Load a class by name at runtime.</td>
              <td>Not supported. The set of types is fixed at build time.</td>
            </tr>
            <tr>
              <td>Feedback loop</td>
              <td>Edit, run, hit the error.</td>
              <td>Edit, rebuild, hit the error earlier.</td>
            </tr>
          </tbody>
        </table>
      </PageSection>

      <PageSection title="Trade-offs">
        <ul>
          <li>
            You must rerun <code>jl build</code> after adding annotations,
            renaming classes or changing constructors. <code>jl dev</code> does
            this for you during development.
          </li>
          <li>
            Generated files can be large and should be treated as build output.
            Never edit <code>lib/_jetleaf/</code> by hand.
          </li>
          <li>
            Packages that rely on <code>dart:mirrors</code> will not work. Check
            dependencies before migrating.
          </li>
          <li>
            Debugging may step through generated code. Reading the generated
            registry is often the fastest way to understand a wiring problem.
          </li>
          <li>
            CI needs the generation step before compilation. Budget for it.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Migrating a reflection-heavy codebase">
        <p>
          Start by finding what actually reflects. Search for
          <code>dart:mirrors</code> and audit dependencies that deserialize by
          type name, scan annotations or build proxies at runtime. Replace each
          one with explicit registration, code generation, or a package that
          generates code ahead of time.
        </p>
        <p>
          Then test in AOT mode early. Many reflection problems only appear
          after <code>dart compile exe</code>, not in the development VM. A
          weekly AOT build catches them before the migration is half done.
        </p>
        <NextLinks
          links={[
            { label: 'AOT compilation', to: '/docs/core-concepts/aot' },
            {
              label: 'Project structure',
              to: '/docs/getting-started/project-structure',
            },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
