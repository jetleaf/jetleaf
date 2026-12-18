import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  Card,
  CardGrid,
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

export default function WhyNative() {
  return (
    <MarketingPage
      title="Native by default"
      description="How Jetleaf replaces dart:mirrors with analyzer-driven code generation for AOT-compiled Dart backends."
      eyebrow="Why Jetleaf / Native"
      heading="No reflection at runtime."
      lead="Dart native executables do not support dart:mirrors, and reflection defeats tree-shaking. Jetleaf moves that work to the build."
    >
      <PageSection title="How it works">
        <p>
          <code>jl build</code> reads your package with the Dart analyzer. For
          every class, constructor, field, method, annotation and route it can
          reach, it writes ordinary Dart: a factory function, a setter, an
          invoker, or a metadata record. Your application imports that code, so
          the entries you use are statically referenced and survive the
          tree-shaker.
        </p>
        <p>
          At runtime there is no lookup by name and no classpath scan. The
          container reads the generated tables and creates objects through the
          same functions a hand-written factory would call.
        </p>
      </PageSection>

      <PageSection title="What gets generated">
        <CardGrid>
          <Card title="Constructors">
            Factory functions for every pod class, including named
            constructors and parameter wiring hints.
          </Card>
          <Card title="Fields and methods">
            Direct setters for injection points and invokers for lifecycle
            hooks, event listeners, scheduled tasks and controller handlers.
          </Card>
          <Card title="Pods and types">
            Definitions, scopes, qualifiers, ordering, and type hierarchy
            metadata, including SDK Error and Exception types.
          </Card>
          <Card title="Annotations">
            Metadata records for every annotation found on scanned
            declarations.
          </Card>
          <Card title="Proxies">
            Interception proxies for components that need method-level advice.
          </Card>
          <Card title="Reachability report">
            A record of what survived analysis and why, useful when a component
            is unexpectedly missing.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="In the entry point">
        <p>
          Development mode wires the generated metadata automatically. For a
          production build, import the generated entry and pass its registrar to
          <code>JetleafApplication.run</code>.
        </p>
        <CodeWindow code={entryCode} filename="bin/main.dart" />
      </PageSection>

      <PageSection title="The trade-off">
        <p>
          Generated metadata has to be current. Run <code>jl build</code> after
          adding annotations, renaming classes or changing constructors. In
          development <code>jl dev</code> does this for you. In CI, generate
          before compiling. The generated directory is
          <code>lib/_jetleaf/</code> and should never be edited by hand.
        </p>
        <NextLinks
          links={[
            {
              label: 'AOT compilation',
              to: '/docs/core-concepts/aot',
            },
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
