import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

const cliCode = `
# Build the AOT registries, proxies and production manifest
jl build

# Start the resident VM manager for fast reloads
jl dev

# Run an entry inside a warm VM
jl run lib/main.dart

# Run test entries (requires jl dev)
jl test --all
`;

export default function WhyTooling() {
  return (
    <MarketingPage
      title="Tooling"
      description="The jl CLI, the resident Jetleaf VM and the Project Builder."
      eyebrow="Why Jetleaf / Tooling"
      heading="The toolchain is part of the framework."
      lead="jetleaf_tools scans your sources, writes the AOT registries and proxies, and runs your app in a resident VM during development. Nothing else is required to build a Jetleaf server."
    >
      <PageSection title="jl in practice">
        <CodeWindow code={cliCode} language="bash" filename="terminal" />
      </PageSection>

      <PageSection title="Commands">
        <CardGrid>
          <Card title="jl build" to="/docs/getting-started/cli">
            Analyzes the package, writes declaration metadata, the runtime
            manifest and the generated registries under lib/_jetleaf/.
          </Card>
          <Card title="jl dev" to="/docs/core-concepts/hot-reload">
            Runs the resident VM manager. It discovers entry points, warms the
            cache, boots one VM per entry and stays alive for fast reloads.
          </Card>
          <Card title="jl run and jl test" to="/docs/getting-started/cli">
            Executes an app or test entry inside a warm VM. Both need jl dev
            running for the project.
          </Card>
          <Card title="jl proxy" to="/docs/getting-started/cli">
            Emits only the interception proxies for stereotype-annotated
            components, useful when inspecting generated code.
          </Card>
          <Card title="jl daemon, status, stop" to="/docs/getting-started/cli">
            IDE and toolchain integration, warm VM state, and process
            shutdown.
          </Card>
          <Card title="Project Builder" href="https://create.jetleaf.hapnium.com">
            Describe an app in the browser and download a ready Jetleaf
            project.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Workspaces">
        <p>
          The CLI understands Dart pub workspaces. When the root
          <code>pubspec.yaml</code> declares a <code>workspace:</code>, most
          commands fan out across members, and each member keeps its own
          <code>.jetleaf/</code> and <code>lib/_jetleaf/</code> output.
        </p>
        <NextLinks
          links={[
            { label: 'jl CLI reference', to: '/docs/getting-started/cli' },
            {
              label: 'Installation',
              to: '/docs/getting-started/installation',
            },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
