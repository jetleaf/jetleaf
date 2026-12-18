import React from 'react';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

const reasons = [
  {
    title: 'One container, not a stack of singletons',
    body: 'Pods have scopes, qualifiers, ordering and lifecycle hooks. Constructor injection is the default, and the container fails at startup when something is missing.',
  },
  {
    title: 'AOT without giving up the container',
    body: 'Constructor calls, field setters, method invokers and route tables are generated at build time. The binary keeps only what your entry point can reach.',
  },
  {
    title: 'Web, CLI and workers from the same code',
    body: 'ApplicationType selects an embedded HTTP server or a plain entry point. Runners, exit codes, scheduling and data access work in both.',
  },
  {
    title: 'Dart all the way down',
    body: 'Sound null safety, a fast development VM and a native compiler. Flutter clients can share models and validation rules with the API.',
  },
];

const replacements = [
  ['HTTP and routing', 'Router, body parsing, serializers, error mapping', 'jetleaf_web'],
  ['Dependency injection', 'Service locator or manual factories', 'Core container'],
  ['Configuration', 'Dotenv loader and hand-written conversion', 'Environment, profiles, @ConfigurationProperty'],
  ['Persistence', 'Driver, query builder and migration tool', 'jetleaf_data plus your driver'],
  ['Security', 'Password hashing, token parsing and guards', 'jetleaf_security'],
  ['Background work', 'Scheduler and retry wrapper', 'jetleaf_scheduling, jetleaf_retry'],
  ['Validation', 'Validator package and error formatting', 'jetleaf_validation'],
  ['Serialization and views', 'Code generation and a template engine', 'jetson, jtl'],
  ['Runtime visibility', 'Logs and ad-hoc counters', 'jetleaf_actuator'],
  ['Build and run', 'Shell scripts around dart run and dart test', 'jl CLI'],
];

export default function Platform() {
  return (
    <MarketingPage
      title="Why Jetleaf"
      description="Why developers build on Jetleaf: one container, AOT without losing dependency injection, web and CLI in one framework, and a clear migration path from Spring or Shelf."
      eyebrow="Platform"
      heading="Why build on Jetleaf?"
      lead="Jetleaf gives Dart applications the structure a large service needs: a container, configuration, lifecycle, runners and optional web, data and security layers. It compiles ahead of time, so none of that structure costs you reflection at runtime."
    >
      <PageSection title="The short version">
        <CardGrid columns={2}>
          {reasons.map((reason) => (
            <Card key={reason.title} title={reason.title}>
              {reason.body}
            </Card>
          ))}
        </CardGrid>
      </PageSection>

      <PageSection title="What you stop assembling">
        <p>
          A Dart backend can be built from small packages. Jetleaf does not
          claim those packages are bad. It claims you end up owning the seams
          between them: the container that knows about the router, the
          configuration that reaches the database client, the shutdown order of
          the queue and the server.
        </p>
        <table>
          <thead>
            <tr>
              <th>Concern</th>
              <th>Typical assembly</th>
              <th>In Jetleaf</th>
            </tr>
          </thead>
          <tbody>
            {replacements.map(([concern, assembly, jetleaf]) => (
              <tr key={concern}>
                <td>{concern}</td>
                <td>{assembly}</td>
                <td>{jetleaf}</td>
              </tr>
            ))}
          </tbody>
        </table>
        <p>
          The packages stay separate in Jetleaf too. The difference is that they
          share one context, one environment and one lifecycle, and you import
          only the ones you use.
        </p>
      </PageSection>

      <PageSection title="Application types">
        <p>
          <code>JetleafApplication</code> detects <code>WEB</code> when
          jetleaf_web is present and <code>NONE</code> otherwise, and{' '}
          <code>jetleaf.application.type</code> overrides it. Web services,
          command-line tools, workers and batch jobs use the same container.
        </p>
        <CardGrid>
          <Card title="Web" to="/platform/web">
            <code>ApplicationType.WEB</code> starts the embedded HTTP server.
            Controllers, filters, uploads, views and a REST client.
          </Card>
          <Card title="CLI and workers" to="/docs/core-concepts/lifecycle">
            <code>ApplicationType.NONE</code> runs your entry point.
            CommandLineRunner, exit codes, scheduled tasks and data access.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Start from what you have">
        <h3>From Spring Boot</h3>
        <p>
          Beans are pods. <code>@Configuration</code> and <code>@Bean</code>{' '}
          become <code>@Configuration</code> and <code>@Pod</code>.{' '}
          <code>@RestController</code>, <code>@GetMapping</code>,{' '}
          <code>@Transactional</code>, <code>@Scheduled</code>,{' '}
          <code>@Retryable</code>, <code>@Cacheable</code>,{' '}
          <code>@PreAuthorize</code> and <code>@Validated</code> all have
          equivalents. What does not carry over is the JVM ecosystem: Hibernate
          and JPA, the full Spring Security filter catalogue, and libraries that
          rely on runtime reflection. Plan to rewrite persistence and security,
          and expect a build step.
        </p>

        <h3>From Shelf or plain Dart</h3>
        <p>
          Shelf is a function from <code>Request</code> to <code>Response</code>.
          Everything else, from routing and injection to configuration,
          validation, authentication and jobs, is a package choice or your own
          code. Jetleaf replaces that assembly with one container and one
          lifecycle. Ordinary Dart libraries still work inside pods.
        </p>

        <h3>From another Dart backend</h3>
        <p>
          Check what you depend on first: database drivers, auth flows, job
          scheduling and deployment target. Jetleaf ships abstractions and
          dialects, not a driver for every database, and its ecosystem is
          smaller than Spring's. If your current framework provides an ORM,
          admin UI or authorization server you rely on, that gap matters more
          than the programming model.
        </p>
      </PageSection>

      <PageSection title="Where it is not a fit">
        <ul>
          <li>
            Your service depends on JVM-only libraries. Stay on the JVM. A
            rewrite is not worth a language change alone.
          </li>
          <li>
            You need a database driver or cloud SDK that does not exist for
            Dart. Jetleaf expects you to provide the client.
          </li>
          <li>
            You need a reactive streaming web stack. Jetleaf's web layer is
            request and response. The core container still works for CLI and
            worker apps.
          </li>
          <li>
            You need a mature third-party integration catalogue. Spring's
            ecosystem is decades deep; Jetleaf's is still growing.
          </li>
          <li>
            You need a UI or mobile framework. Jetleaf is a Dart application
            framework, not Flutter.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Application areas">
        <CardGrid>
          <Card title="Microservices" to="/platform/microservices">
            Independently deployable services with discovery, RPC and messaging handled by Dart packages.
          </Card>
          <Card title="Event-driven" to="/platform/event-driven">
            In-process application events, plus broker clients when events must survive a restart.
          </Card>
          <Card title="Web" to="/platform/web">
            Routing, binding, responses, filters, uploads and error handling.
          </Card>
          <Card title="Serverless" to="/platform/serverless">
            Short-lived function entries that reuse the container without a server.
          </Card>
          <Card title="Batch" to="/platform/batch">
            Finite data jobs with runners, exit codes, transactions, retries and scheduling.
          </Card>
          <Card title="Reactive" to="/platform/reactive">
            What Dart's async model gives you, what reactive streams add, and where the line is.
          </Card>
          <Card title="AI" to="/platform/ai">
            Model SDKs, vector stores and prompt endpoints wired through the container.
          </Card>
          <Card title="Cloud" to="/platform/cloud">
            External configuration, containers, provider SDKs and the twelve-factor basics.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Framework internals">
        <CardGrid>
          <Card title="Native" to="/platform/native">
            Generated registries instead of reflection, and what that costs.
          </Card>
          <Card title="Data" to="/platform/data">
            Entities, repositories, transactions, migrations and dialects.
          </Card>
          <Card title="Security" to="/platform/security">
            Providers, filter chains, JWT, OAuth2 and method security.
          </Card>
          <Card title="Tooling" to="/platform/tooling">
            The jl CLI, resident VM, generated code and Project Builder.
          </Card>
        </CardGrid>
        <NextLinks
          links={[
            { label: 'Read the introduction', to: '/docs/intro' },
            { label: 'All guides', to: '/guides' },
            { label: 'All packages', to: '/packages' },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
