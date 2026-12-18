import React from 'react';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

export default function WhyJetleaf() {
  return (
    <MarketingPage
      title="Why Jetleaf"
      description="What Jetleaf changes for Dart backends: ahead-of-time compilation, a Spring-style container, and one native binary."
      eyebrow="Why Jetleaf"
      heading="A Dart backend that ships as one native binary."
      lead="Jetleaf takes the parts of a backend framework you expect from Spring and builds them for Dart's ahead-of-time compiler. No mirrors, no runtime scanning, no separate runtime to install."
    >
      <PageSection title="What that changes">
        <CardGrid>
          <Card title="Startup is predictable">
            Every pod, route and injection point is known before the binary is
            built. The server starts from a generated table, not from a scan of
            the classpath.
          </Card>
          <Card title="The binary stays small">
            Generated code is ordinary Dart, reachable through imports. The
            tree-shaker keeps what you use and drops the rest.
          </Card>
          <Card title="Wiring errors arrive at build time">
            A missing dependency, a duplicate route or an unknown annotation
            fails the build instead of the first request.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Explore the reasons">
        <CardGrid>
          <Card title="Native by default" to="/why-jetleaf/native">
            How the analyzer and generated registries replace dart:mirrors.
          </Card>
          <Card title="HTTP APIs" to="/why-jetleaf/web">
            Controllers, routing, request binding, filters and error handling.
          </Card>
          <Card title="Data access" to="/why-jetleaf/data">
            Repositories, query derivation, transactions and migrations.
          </Card>
          <Card title="Security" to="/why-jetleaf/security">
            Authentication providers, JWT, filter chains and method security.
          </Card>
          <Card title="Tooling" to="/why-jetleaf/tooling">
            The jl CLI, the resident VM and the Project Builder.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="The programming model">
        <p>
          Jetleaf uses the same ideas as Spring: managed objects called pods,
          constructor injection, stereotype annotations, configuration classes,
          profiles, application events and lifecycle hooks. If you know Spring,
          most of the shape will be familiar. The difference is in what the
          compiler can see.
        </p>
        <NextLinks
          links={[
            { label: 'Read the introduction', to: '/docs/intro' },
            {
              label: 'The IoC container',
              to: '/docs/core-concepts/ioc-container',
            },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
