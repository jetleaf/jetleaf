import React from 'react';
import Link from '@docusaurus/Link';
import MarketingPage, {
  Card,
  CardGrid,
  PageSection,
} from '@site/src/components/MarketingPage';

function PackageLinks({ docs, pub }: { docs: string; pub: string }) {
  return (
    <p>
      <Link to={docs}>Docs</Link>
      {' · '}
      <a href={`https://pub.dev/packages/${pub}`}>pub.dev</a>
    </p>
  );
}

export default function Packages() {
  return (
    <MarketingPage
      title="Packages"
      description="Every Jetleaf package, what it does, and where to read the documentation."
      eyebrow="Packages"
      heading="One container, thirteen packages."
      lead="The core runtime is small. Web, data, security and the rest are separate packages, so an application only pays for what it imports."
    >
      <PageSection title="Core">
        <CardGrid>
          <Card title="jetleaf">
            <p>
              The bundle most applications depend on: application entry point,
              lifecycle, logging, configuration and re-exports.
            </p>
            <PackageLinks docs="/docs/intro" pub="jetleaf" />
          </Card>
          <Card title="jetleaf_core">
            <p>
              IoC container, pods, environment and properties, events, type
              system and conversion.
            </p>
            <PackageLinks
              docs="/docs/core-concepts/ioc-container"
              pub="jetleaf_core"
            />
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Web and data">
        <CardGrid>
          <Card title="jetleaf_web">
            <p>
              HTTP server, REST controllers, routing, content negotiation,
              multipart, CORS, CSRF and exception advice.
            </p>
            <PackageLinks docs="/docs/web/overview" pub="jetleaf_web" />
          </Card>
          <Card title="jetleaf_data">
            <p>
              Entities, repositories, query derivation, paging, transactions,
              migrations and isolated SQL and document dialects.
            </p>
            <PackageLinks docs="/docs/data/overview" pub="jetleaf_data" />
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Ecosystem">
        <CardGrid>
          <Card title="jetson">
            <p>JSON, XML and YAML object mapping with naming strategies.</p>
            <PackageLinks docs="/docs/ecosystem/jetson" pub="jetson" />
          </Card>
          <Card title="jtl">
            <p>Jetleaf Template Language for server-rendered HTML.</p>
            <PackageLinks docs="/docs/ecosystem/jtl" pub="jtl" />
          </Card>
          <Card title="jetleaf_security">
            <p>
              Authentication, JWT and OAuth2, filter chains, method security
              and password hashing.
            </p>
            <PackageLinks docs="/docs/ecosystem/security" pub="jetleaf_security" />
          </Card>
          <Card title="jetleaf_validation">
            <p>Constraint annotations and executable validators.</p>
            <PackageLinks
              docs="/docs/ecosystem/validation"
              pub="jetleaf_validation"
            />
          </Card>
          <Card title="jetleaf_scheduling">
            <p>Cron, fixed-rate and fixed-delay scheduled tasks.</p>
            <PackageLinks
              docs="/docs/ecosystem/scheduling"
              pub="jetleaf_scheduling"
            />
          </Card>
          <Card title="jetleaf_retry">
            <p>Declarative retries, backoff policies and recovery methods.</p>
            <PackageLinks docs="/docs/ecosystem/retry" pub="jetleaf_retry" />
          </Card>
          <Card title="jetleaf_resource">
            <p>Caching, cache eviction and rate limiting.</p>
            <PackageLinks docs="/docs/ecosystem/resource" pub="jetleaf_resource" />
          </Card>
          <Card title="jetleaf_actuator">
            <p>
              Performance records, memory readings and monitoring reports.
            </p>
            <PackageLinks docs="/docs/ecosystem/actuator" pub="jetleaf_actuator" />
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Tooling">
        <CardGrid>
          <Card title="jetleaf_tools">
            <p>
              The jl CLI: static scanner, resident VM manager, AOT registry and
              proxy generation.
            </p>
            <PackageLinks docs="/docs/getting-started/cli" pub="jetleaf_tools" />
          </Card>
        </CardGrid>
      </PageSection>
    </MarketingPage>
  );
}
