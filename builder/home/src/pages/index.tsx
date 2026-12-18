import React from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import useDocusaurusContext from '@docusaurus/useDocusaurusContext';
import Layout from '@theme/Layout';
import CodeWindow from '@site/src/components/CodeWindow';
import { ArrowRight } from 'lucide-react';
import styles from './index.module.css';

const heroCode = `
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class MyApplication implements CommandLineRunner {
  final ReportService _reports;

  MyApplication(this._reports);

  @override
  Future<void> run(List<String> args) async {
    await _reports.generate(args);
  }
}

void main(List<String> args) async {
  final app = JetleafApplication(MyApplication())
    ..setApplicationType(ApplicationType.NONE);
  final context = await app.create(args);
  await JetleafApplication.exit(context!, []);
}
`;

const quickStartCode = `
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/hello')
class HelloController {
  @GetMapping(path: '/{name}')
  Map<String, String> greet(@PathVariable(value: 'name') String name) {
    return {'message': 'Hello, $name!'};
  }
}

@JetleafApplicationStarter()
class MyApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(MyApplication(), args);
}
`;

const webShowcaseCode = `
@RestController('/jobs')
class JobController {
  final JobService _jobs;

  JobController(this._jobs);

  @GetMapping(path: '/{id}')
  Future<Job> get(@PathVariable(value: 'id') String id) {
    return _jobs.findById(id);
  }
}

void main(List<String> args) async {
  await JetleafApplication.run(JobApplication(), args);
}
`;

const cliShowcaseCode = `
@JetleafApplicationStarter()
class JobApplication implements CommandLineRunner {
  final JobService _jobs;

  JobApplication(this._jobs);

  @override
  Future<void> run(List<String> args) async {
    await _jobs.runPending(args);
  }
}

void main(List<String> args) async {
  final app = JetleafApplication(JobApplication())
    ..setApplicationType(ApplicationType.NONE);
  final context = await app.create(args);
  await JetleafApplication.exit(context!, []);
}
`;

const capabilities = [
  {
    title: 'Container and configuration',
    to: '/docs/core-concepts/ioc-container',
    items: [
      'Pods with singleton and prototype scopes',
      'Constructor, field and factory-method injection',
      'Qualifiers, @Primary, @Lazy and @Order',
      'Profiles, @ConfigurationProperty and @Value',
      'Layered environment and command-line overrides',
    ],
  },
  {
    title: 'Application lifecycle',
    to: '/docs/core-concepts/lifecycle',
    items: [
      '@PostConstruct, @PreDestroy and @Cleanup',
      'InitializingPod and DisposablePod',
      'Application events and typed listeners',
      'ApplicationRunner, CommandLineRunner and exit codes',
      'Graceful shutdown on SIGINT and SIGTERM',
    ],
  },
  {
    title: 'HTTP and views',
    to: '/docs/web/overview',
    items: [
      '@RestController, @Controller and mapping annotations',
      'Path, query, header, cookie, body, part and matrix binding',
      'ResponseBody, status codes and content negotiation',
      'Filters, interceptors, CORS and CSRF',
      'Controller advice and exception resolvers',
      'JTL templates, WebView and Renderable views',
      'RestClient for outbound calls',
    ],
  },
  {
    title: 'Persistence',
    to: '/docs/data/overview',
    items: [
      'Entity mapping, relationships and auditing fields',
      'Repositories, paging and sorting',
      'Derived queries, JQL and native @Query',
      '@Transactional with propagation and isolation',
      'Versioned migrations and ddl-auto modes',
      'PostgreSQL, MySQL, SQLite and MongoDB dialects',
    ],
  },
  {
    title: 'Security',
    to: '/docs/ecosystem/security',
    items: [
      'Authentication providers and ProviderManager',
      'Filter chains with per-URL authorization',
      'JWT (HMAC), OAuth2 resource server and JWK sets',
      'Method security with @PreAuthorize and friends',
      'Argon2id, BCrypt and PBKDF2 password encoders',
      'Session policies, CSRF, CORS and auth events',
    ],
  },
  {
    title: 'Ecosystem',
    to: '/docs/ecosystem',
    items: [
      'Validation constraints and custom validators',
      'Scheduling with cron, fixed rate and fixed delay',
      'Retry with backoff and @Recover fallbacks',
      'Caching and fixed-window rate limiting',
      'Jetson JSON, XML and YAML mapping',
      'JTL server-rendered templates',
      'Actuator performance and memory monitoring',
    ],
  },
  {
    title: 'Tooling',
    to: '/docs/getting-started/cli',
    items: [
      'jl build for AOT registries, proxies and manifests',
      'jl dev resident VM for fast reloads',
      'jl run and jl test inside warm VMs',
      'jl proxy, jl daemon, jl status and jl stop',
      'Project Builder scaffolding in the browser',
    ],
  },
];

const packageLinks = [
  ['jetleaf', '/docs/intro'],
  ['jetleaf_core', '/docs/core-concepts/ioc-container'],
  ['jetleaf_web', '/docs/web/overview'],
  ['jetleaf_data', '/docs/data/overview'],
  ['jetleaf_security', '/docs/ecosystem/security'],
  ['jetleaf_scheduling', '/docs/ecosystem/scheduling'],
  ['jetleaf_retry', '/docs/ecosystem/retry'],
  ['jetleaf_validation', '/docs/ecosystem/validation'],
  ['jetson', '/docs/ecosystem/jetson'],
  ['jtl', '/docs/ecosystem/jtl'],
  ['jetleaf_resource', '/docs/ecosystem/resource'],
  ['jetleaf_actuator', '/docs/ecosystem/actuator'],
  ['jetleaf_tools', '/docs/getting-started/cli'],
];

const docLinks = [
  {
    title: 'Getting started',
    desc: 'Install Jetleaf and run your first application.',
    to: '/docs/getting-started/installation',
  },
  {
    title: 'Core concepts',
    desc: 'The IoC container, pods, configuration and lifecycle.',
    to: '/docs/core-concepts/ioc-container',
  },
  {
    title: 'Web',
    desc: 'Controllers, routing, filters and error handling.',
    to: '/docs/web/overview',
  },
  {
    title: 'Data',
    desc: 'Entities, repositories, queries and transactions.',
    to: '/docs/data/overview',
  },
  {
    title: 'Ecosystem',
    desc: 'Security, scheduling, retry, validation, caching and more.',
    to: '/docs/ecosystem',
  },
  {
    title: 'Guides',
    desc: 'Build a blog API, add authentication, deploy it.',
    to: '/docs/guides/build-a-blog-api',
  },
];

function Hero() {
  return (
    <section className={styles.hero}>
      <div className={styles.heroGlowA} aria-hidden="true" />
      <div className={styles.heroGlowB} aria-hidden="true" />
      <div className={`jl-container ${styles.heroInner}`}>
        <div className={styles.heroCopy}>
          <div className={styles.heroBadge}>Jetleaf 2.x for Dart 3.9+</div>
          <h1 className={styles.heroTitle}>
            A Dart application framework built for{' '}
            <span className={styles.heroAccent}>AOT</span>.
          </h1>
          <p className={styles.heroLead}>
            Jetleaf gives Dart applications a container, configuration,
            lifecycle and CLI runners, plus optional web, data and security
            layers. Everything is resolved at build time, so your app compiles
            to a native executable without <code>dart:mirrors</code>.
          </p>
          <div className={styles.heroActions}>
            <Link className={styles.btnPrimary} to="/docs/getting-started/installation">
              Get started
              <ArrowRight size={17} />
            </Link>
            <Link className={styles.btnGhost} to="/platform">
              Explore the platform
            </Link>
          </div>
        </div>
        <div className={styles.heroVisual}>
          <div className={styles.heroCodeWrap}>
            <CodeWindow code={heroCode} filename="bin/main.dart" />
          </div>
        </div>
      </div>
    </section>
  );
}

function AppTypeShowcase() {
  return (
    <section className="jl-section">
      <div className="jl-container">
        <span className="jl-eyebrow">CLI and WEB</span>
        <h2 className="jl-section-title">
          One framework. Two ways to run it.
        </h2>
        <p className="jl-section-subtitle">
          <code>ApplicationType</code> decides whether Jetleaf starts an HTTP
          server or just runs your entry point. The container, configuration,
          lifecycle and AOT build are the same on both sides.
        </p>

        <div className={styles.showcaseGrid}>
          <article className={styles.showcasePanel}>
            <div className={styles.showcaseHead}>
              <span className={`${styles.showcaseBadge} ${styles.showcaseBadgeWeb}`}>
                WEB
              </span>
              <span className={styles.showcaseLabel}>ApplicationType.WEB</span>
            </div>
            <h3 className={styles.showcaseTitle}>Serve HTTP</h3>
            <p className={styles.showcaseText}>
              Controllers, filters, uploads, views and an outbound REST client
              on an embedded server.
            </p>
            <CodeWindow code={webShowcaseCode} filename="lib/main.dart" />
            <ul className={styles.showcaseList}>
              <li>REST controllers and mapping annotations</li>
              <li>Request binding and content negotiation</li>
              <li>JTL views and RestClient</li>
              <li>Error advice and CORS/CSRF filters</li>
            </ul>
          </article>

          <article className={styles.showcasePanel}>
            <div className={styles.showcaseHead}>
              <span className={`${styles.showcaseBadge} ${styles.showcaseBadgeCli}`}>
                CLI
              </span>
              <span className={styles.showcaseLabel}>ApplicationType.NONE</span>
            </div>
            <h3 className={styles.showcaseTitle}>Run and exit</h3>
            <p className={styles.showcaseText}>
              Runners receive parsed arguments, injected dependencies and a
              process exit code. No server is started.
            </p>
            <CodeWindow code={cliShowcaseCode} filename="bin/main.dart" />
            <ul className={styles.showcaseList}>
              <li>CommandLineRunner and ApplicationRunner</li>
              <li>ExitCodeGenerator and process exit</li>
              <li>Scheduled, retryable and data-backed jobs</li>
              <li>Graceful shutdown hooks</li>
            </ul>
          </article>
        </div>

        <div className={styles.showcaseStrip}>
          {[
            'Constructor injection',
            'Profiles and configuration',
            'Application events',
            'Lifecycle hooks',
            'Generated AOT registries',
            'Native executable',
          ].map((item) => (
            <span key={item} className={styles.stripChip}>
              {item}
            </span>
          ))}
        </div>
      </div>
    </section>
  );
}

function Capabilities() {
  return (
    <section className={`jl-section ${styles.capSection}`}>
      <div className="jl-container">
        <span className="jl-eyebrow">What is inside</span>
        <h2 className="jl-section-title">
          The whole framework, not a router with extras.
        </h2>
        <div className={styles.capGrid}>
          {capabilities.map((group) => (
            <div key={group.title} className={styles.capItem}>
              <h3>
                <Link to={group.to}>{group.title}</Link>
              </h3>
              <ul>
                {group.items.map((item) => (
                  <li key={item}>{item}</li>
                ))}
              </ul>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}

function QuickStart() {
  return (
    <section className="jl-section">
      <div className="jl-container">
        <div className={styles.quickGrid}>
          <div>
            <span className="jl-eyebrow">Quick start</span>
            <h2 className="jl-section-title">Run it locally.</h2>
            <p className="jl-section-subtitle">
              Add the packages, generate the build metadata, and start the app.
              This example is a small web service; the same commands run a CLI
              app with <code>ApplicationType.NONE</code>.
            </p>
            <div className={styles.quickLinks}>
              <Link className={styles.btnPrimary} to="/docs/getting-started/cli">
                jl CLI reference <ArrowRight size={16} />
              </Link>
              <Link className={styles.btnGhost} to="/docs/getting-started/first-application">
                First application guide
              </Link>
            </div>
          </div>
          <div className={styles.quickRight}>
            <div className={styles.terminal}>
              <div className={styles.terminalBar}>
                <span className={styles.terminalDot} />
                <span className={styles.terminalDot} />
                <span className={styles.terminalDot} />
                <span className={styles.terminalTitle}>terminal</span>
              </div>
              <pre>
                <code>
                  <span className={styles.prompt}>$</span> dart pub add jetleaf jetleaf_web{'\n'}
                  <span className={styles.prompt}>$</span> dart run jetleaf_tools build{'\n'}
                  <span className={styles.prompt}>$</span> dart run bin/main.dart{'\n'}
                </code>
              </pre>
            </div>
            <CodeWindow code={quickStartCode} filename="lib/main.dart" />
          </div>
        </div>
      </div>
    </section>
  );
}

function AotNote() {
  return (
    <section className={`jl-section ${styles.aotSection}`}>
      <div className="jl-container">
        <div className={styles.aotGrid}>
          <div>
            <span className="jl-eyebrow">AOT</span>
            <h2 className="jl-section-title">Why there is no reflection</h2>
            <p className="jl-section-subtitle">
              Dart native executables cannot use <code>dart:mirrors</code>, and
              reflection defeats tree-shaking. Jetleaf reads your source with
              the Dart analyzer during <code>jl build</code> and writes ordinary
              Dart registries: constructor calls, field setters, method invokers
              and route tables. Your app imports that code, so every reachable
              declaration stays in the binary.
            </p>
            <Link className={styles.archLink} to="/docs/core-concepts/aot">
              How AOT compilation works <ArrowRight size={15} />
            </Link>
          </div>
          <ul className={styles.aotList}>
            <li>
              <strong>Build time</strong>
              <code>jl build</code> scans the package and writes
              <code>lib/_jetleaf/main/</code>.
            </li>
            <li>
              <strong>Runtime</strong>
              The generated registrar is a function table, loaded by a normal
              import.
            </li>
            <li>
              <strong>Production</strong>
              <code>dart compile exe bin/main.dart</code> produces a
              self-contained binary.
            </li>
          </ul>
        </div>
      </div>
    </section>
  );
}

function Packages() {
  return (
    <section className="jl-section">
      <div className="jl-container">
        <div className={styles.packageHead}>
          <div>
            <span className="jl-eyebrow">Packages</span>
            <h2 className="jl-section-title">Thirteen packages, one model.</h2>
          </div>
          <Link className={styles.archLink} to="/packages">
            All packages <ArrowRight size={15} />
          </Link>
        </div>
        <div className={styles.packageStrip}>
          {packageLinks.map(([name, to]) => (
            <Link key={name} to={to} className={styles.packageChip}>
              {name}
            </Link>
          ))}
        </div>
      </div>
    </section>
  );
}

function DocsIndex() {
  return (
    <section className={`jl-section ${styles.docsSection}`}>
      <div className="jl-container">
        <h2 className="jl-section-title">Documentation</h2>
        <div className={styles.docsGrid}>
          {docLinks.map((doc) => (
            <Link key={doc.title} to={doc.to} className={styles.docsCard}>
              <h3 className={styles.docsCardTitle}>{doc.title}</h3>
              <p className={styles.docsCardDesc}>{doc.desc}</p>
            </Link>
          ))}
        </div>
      </div>
    </section>
  );
}

function CtaBand() {
  return (
    <section className={styles.ctaBand}>
      <div className={styles.ctaArt} aria-hidden="true">
        <span className={styles.ctaGrid} />
        <span className={styles.ctaStripe} />
        <span className={styles.ctaLeaf} />
        <span className={styles.ctaRing} />
        <span className={styles.ctaSquare} />
      </div>
      <div className={styles.ctaInner}>
        <div className={styles.ctaCopy}>
          <span className={styles.ctaEyebrow}>Documentation</span>
          <h2>Start with the introduction.</h2>
          <p>It covers the runtime model, package layout and where to go next.</p>
        </div>
        <div className={styles.ctaActions}>
          <Link className={styles.btnWhite} to="/docs/intro">
            Read the docs <ArrowRight size={16} />
          </Link>
          <Link className={styles.btnOutlineLight} href="https://github.com/jetleaf/jetleaf">
            GitHub
          </Link>
        </div>
      </div>
    </section>
  );
}

export default function Home() {
  const { siteConfig } = useDocusaurusContext();
  return (
    <Layout>
      <Head>
        <title>Jetleaf: a Dart application framework built for AOT</title>
        <meta name="description" content={siteConfig.tagline} />
      </Head>
      <Hero />
      <AppTypeShowcase />
      <Capabilities />
      <QuickStart />
      <AotNote />
      <Packages />
      <DocsIndex />
      <CtaBand />
    </Layout>
  );
}
