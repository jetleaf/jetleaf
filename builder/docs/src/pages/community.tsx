import React from 'react';
import Link from '@docusaurus/Link';
import MarketingPage, {
  Card,
  CardGrid,
  PageSection,
} from '@site/src/components/MarketingPage';

export default function Community() {
  return (
    <MarketingPage
      title="Community"
      description="Where to find Jetleaf, report a problem and contribute."
      eyebrow="Community"
      heading="Work in the open."
      lead="Jetleaf is developed on GitHub. The documentation, issues and packages are public, and the same repository holds the framework, the tooling and the docs site."
    >
      <PageSection title="Find the project">
        <CardGrid>
          <Card title="GitHub" href="https://github.com/jetleaf/jetleaf">
            <p>Source code, issues and pull requests for the framework.</p>
          </Card>
          <Card
            title="Issue tracker"
            href="https://github.com/jetleaf/jetleaf/issues"
          >
            <p>Bug reports, questions and feature requests.</p>
          </Card>
          <Card title="pub.dev" href="https://pub.dev/packages/jetleaf">
            <p>Published packages, versions and changelogs.</p>
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Reporting a problem">
        <p>
          A useful report can be reproduced. Include the Dart version
          (<code>dart --version</code>), the Jetleaf package and version, the
          smallest code that shows the problem, what you expected and what
          happened. If the failure involves generated code, say whether
          <code>jl build</code> was run and paste the relevant output.
        </p>
      </PageSection>

      <PageSection title="Contributing">
        <p>
          Issues and pull requests are welcome. For code changes, run
          <code>dart analyze</code> and the package tests from the package root
          before opening a pull request. Tests run from package roots because
          generated registry paths are relative to the working directory. The
          repository is a Dart workspace, so <code>dart pub get</code> at the
          root resolves every member.
        </p>
      </PageSection>

      <PageSection title="Releases">
        <p>
          Package versions and changelogs are published on pub.dev. For the
          changes across a release, see the{' '}
          <a href="https://github.com/jetleaf/jetleaf/releases">GitHub releases</a>{' '}
          page and the <Link to="/docs/release-notes">release notes</Link>.
        </p>
      </PageSection>
    </MarketingPage>
  );
}
