import React from 'react';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

export default function Platform() {
  return (
    <MarketingPage
      title="Platform"
      description="What Jetleaf is for, who should use it, and when migrating from Spring Boot, Shelf or another Dart backend makes sense."
      eyebrow="Platform"
      heading="A Dart application framework with a compiler in the loop."
      lead="Jetleaf is for teams that want Spring's structure without the JVM, or Dart's native compiler without assembling a stack from a dozen packages. Web services are one application type. CLI tools, workers and batch jobs use the same container, lifecycle and build pipeline."
    >
      <PageSection title="Who it is for">
        <CardGrid>
          <Card title="Dart and Flutter teams">
            Keep one language and one package manager for the API and the
            client. Share models and validation rules where that helps.
          </Card>
          <Card title="JVM teams moving to native">
            You know the Spring programming model and want a smaller runtime,
            faster startup and a single executable.
          </Card>
          <Card title="Small backend teams">
            One container for HTTP, data, security, validation, jobs, caching
            and monitoring instead of a hand-assembled stack.
          </Card>
          <Card title="CLI and automation teams">
            Command-line tools, daemons and batch jobs with injected
            dependencies, runners and exit codes, without a web server.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Application types">
        <p>
          <code>JetleafApplication</code> decides what to start from
          <code>ApplicationType</code>. By default it detects{' '}
          <code>WEB</code> when jetleaf_web is present and <code>NONE</code>{' '}
          otherwise; <code>jetleaf.application.type</code> overrides it.{' '}
          <code>WEB</code> starts the embedded HTTP server. <code>NONE</code>,
          named <code>CLI</code>, skips the server and runs your runners, which
          is what a command-line tool, worker or batch job needs.
        </p>
        <CardGrid>
          <Card title="Web" to="/platform/web">
            <code>ApplicationType.WEB</code> with jetleaf_web on the classpath.
            Controllers, filters, uploads, REST client and server-rendered
            views.
          </Card>
          <Card title="CLI and workers">
            <code>ApplicationType.NONE</code> with <code>CommandLineRunner</code>,
            <code>ApplicationRunner</code>, <code>ExitCodeGenerator</code> and
            <code>ApplicationType</code> aware lifecycle hooks. Scheduling,
            retry and data access work the same way.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Start from what you have">
        <h3>From Spring Boot</h3>
        <p>
          The programming model maps closely. Beans are pods.
          <code>@Configuration</code> and <code>@Bean</code> become
          <code>@Configuration</code> and <code>@Pod</code>.
          <code>@RestController</code>, <code>@GetMapping</code>,
          <code>@Transactional</code>, <code>@Scheduled</code>,
          <code>@Retryable</code>, <code>@Cacheable</code>,
          <code>@PreAuthorize</code> and <code>@Validated</code> all have
          equivalents.
        </p>
        <p>
          What does not carry over is the JVM ecosystem: Hibernate and JPA, the
          full Spring Security filter catalogue, and any library that relies on
          runtime reflection. Plan to rewrite the persistence and security
          layers rather than port them line by line, and expect a build step
          (<code>jl build</code>) in your workflow.
        </p>

        <h3>From Shelf or plain Dart</h3>
        <p>
          Shelf is a function from <code>Request</code> to <code>Response</code>.
          Everything else, including routing, dependency injection,
          configuration, JSON, validation, authentication, database access and
          background jobs, is a package choice or your own code. Jetleaf
          replaces that assembly with one container, one lifecycle and one
          configuration model. You can still use ordinary Dart libraries inside
          pods.
        </p>

        <h3>From another Dart backend</h3>
        <p>
          Check the parts you depend on before committing: database drivers,
          authentication flows, job scheduling and deployment target. Jetleaf
          ships abstractions and dialects, not a driver for every database, and
          its ecosystem is smaller than Spring's. If your current framework
          provides an ORM, admin UI or authorization server you rely on, that
          gap matters more than the programming model.
        </p>
      </PageSection>

      <PageSection title="Why teams pick it">
        <CardGrid>
          <Card title="AOT without losing the container">
            Constructor injection, scopes, qualifiers, lifecycle hooks and
            proxies still work after compilation, in web and CLI apps alike.
            The metadata is generated instead of reflected.
          </Card>
          <Card title="A familiar shape">
            Stereotypes, configuration classes, profiles, events, runners and
            method-level annotations. A Spring developer can read the codebase
            on day one.
          </Card>
          <Card title="One lifecycle">
            The server, database clients, scheduled tasks and caches share the
            same context and shutdown sequence.
          </Card>
          <Card title="Batteries with boundaries">
            Web, data, security, validation, scheduling, retry, caching,
            templating, serialization and monitoring are separate packages.
            Import what you use.
          </Card>
          <Card title="The toolchain ships with it">
            The jl CLI scans, generates, runs a resident VM and emits proxies.
            The Project Builder scaffolds a working app.
          </Card>
          <Card title="Dart all the way down">
            Sound null safety, a fast VM for development, and a native compiler
            for production. No interop layer between the language and the
            runtime.
          </Card>
        </CardGrid>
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
            request and response. The core container is still usable for CLI and
            worker apps.
          </li>
          <li>
            You only need a short script. A plain Dart file with no framework is
            simpler.
          </li>
          <li>
            You need a large third-party integration catalogue. Spring's
            ecosystem is decades deep; Jetleaf's is still growing.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Explore the platform">
        <CardGrid>
          <Card title="Native" to="/platform/native">
            How generated registries replace reflection, and what that costs.
          </Card>
          <Card title="Web" to="/platform/web">
            Routing, request binding, responses, filters and error handling.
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
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
