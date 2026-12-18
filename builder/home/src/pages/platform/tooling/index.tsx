import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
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

export default function PlatformTooling() {
  return (
    <MarketingPage
      title="Tooling"
      description="The jl CLI, the resident Jetleaf VM, generated code and the Project Builder."
      eyebrow="Platform / Tooling"
      heading="The toolchain is part of the framework."
      lead="Ahead-of-time compilation needs a build pipeline, and Dart development benefits from a warm VM. jetleaf_tools provides both, plus the proxy generation that method interception depends on."
    >
      <PageSection title="jl in practice">
        <CodeWindow code={cliCode} language="bash" filename="terminal" />
      </PageSection>

      <PageSection title="Commands">
        <table>
          <thead>
            <tr>
              <th>Command</th>
              <th>Purpose</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>jl build</td>
              <td>
                Scans the package and writes declaration metadata, the runtime
                manifest, generated registries and proxies. <code>--test</code>{' '}
                includes test declarations. <code>--skip-tree-shaking</code> is
                for diagnosing missing metadata.
              </td>
            </tr>
            <tr>
              <td>jl dev</td>
              <td>
                Runs the resident VM manager: discovers entries, warms the
                cache, boots one VM per entry and stays alive for fast reloads.
              </td>
            </tr>
            <tr>
              <td>jl run &lt;file&gt;</td>
              <td>
                Runs an app entry in its warm VM. Falls back to a direct build
                and <code>dart run</code> if the manager is not reachable.
              </td>
            </tr>
            <tr>
              <td>jl test [file] --all</td>
              <td>Runs test entries in warm VMs. Requires jl dev.</td>
            </tr>
            <tr>
              <td>jl proxy</td>
              <td>
                Emits only the interception proxies for stereotype-annotated
                components. Useful when inspecting generated code.
              </td>
            </tr>
            <tr>
              <td>jl daemon</td>
              <td>Runs the builder daemon for IDE and external tooling.</td>
            </tr>
            <tr>
              <td>jl status / jl stop</td>
              <td>Shows warm VM state or stops one entry, all VMs and the manager.</td>
            </tr>
          </tbody>
        </table>
      </PageSection>

      <PageSection title="The resident VM">
        <p>
          <code>jl dev</code> is not a watch-only dev server. It keeps a manager
          process alive, watches sources, rewrites caches and routes reloads to
          the app VM. That is what gives sub-second loops. <code>jl test</code>{' '}
          and <code>jl run</code> depend on it being up.
        </p>
        <p>
          In CI, do not start the resident manager. Use
          <code>jl build --test</code> followed by <code>dart test</code>, or
          <code>jl build</code> followed by <code>dart compile exe</code>.
        </p>
      </PageSection>

      <PageSection title="Generated code is part of the build">
        <p>
          <code>lib/_jetleaf/main.dart</code> and the registries beside it are
          generated output. They are imported by your entry point so the
          tree-shaker keeps them. Commit them or regenerate them in CI, but
          never edit them by hand. The same goes for proxies under
          <code>lib/_jetleaf/proxies/</code>.
        </p>
      </PageSection>

      <PageSection title="Project Builder">
        <p>
          If you would rather start from a working project, the
          <a href="https://create.jetleaf.hapnium.com"> Project Builder</a>
          describes an app in the browser and produces a Jetleaf project you can
          download and run. It is a starting point, not a runtime dependency.
        </p>
      </PageSection>

      <PageSection title="Migrating your workflow">
        <ul>
          <li>
            Development: replace <code>dart run</code> with{' '}
            <code>jl dev</code> plus <code>jl run</code> if you want warm
            reloads. Plain <code>dart run</code> still works.
          </li>
          <li>
            Tests: <code>dart test</code> works without a manager;{' '}
            <code>jl test</code> needs <code>jl dev</code>.
          </li>
          <li>
            CI: run <code>jl build --test</code> before tests and{' '}
            <code>jl build</code> before <code>dart compile exe</code>.
          </li>
          <li>
            Workspaces: from a pub workspace root, <code>jl build</code> and{' '}
            <code>jl dev</code> fan out to every member.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Trade-offs">
        <ul>
          <li>
            The CLI is young and its flags change. Pin <code>jetleaf_tools</code>{' '}
            in CI.
          </li>
          <li>
            There is no Jetleaf-specific editor extension. The CLI works with
            any editor.
          </li>
          <li>
            Generated code adds noise to diffs. Keep it out of code review or
            review it deliberately.
          </li>
        </ul>
        <NextLinks
          links={[
            { label: 'jl CLI reference', to: '/docs/getting-started/cli' },
            {
              label: 'Installation',
              to: '/docs/getting-started/installation',
            },
            { label: 'Hot reload', to: '/docs/core-concepts/hot-reload' },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
