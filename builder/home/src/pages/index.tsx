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
  final context = await JetleafApplication.run(MyApplication(), args);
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
  final context = await JetleafApplication.run(JobApplication(), args);
  await JetleafApplication.exit(context!, []);
}
`;

const contextCode = `
final context = await JetleafApplication.run(MyApplication(), args);

final reports = await context!.getPod<ReportService>('reportService');
await reports.generate();

print(context.getDefinitionNames().length); // registered pods
await context.close();
`;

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

function ApplicationContext() {
  const responsibilities = [
    ['Pods', 'Defines, creates, wires, scopes and destroys every managed object.'],
    ['Environment', 'Profiles, property sources, conversion, @Value and @ConfigurationProperty.'],
    ['Events', 'Publishes application events and dispatches them to typed listeners.'],
    ['Lifecycle', 'Runs @PostConstruct, runners, @PreDestroy and graceful shutdown.'],
    ['Resources', 'Loads assets and holds the generated type metadata.'],
    ['Web attachment', 'Starts and stops the HTTP server when ApplicationType is WEB.'],
  ];

  return (
    <section className={`jl-section ${styles.capSection}`}>
      <div className="jl-container">
        <div className={styles.contextGrid}>
          <div>
            <span className="jl-eyebrow">Runtime</span>
            <h2 className="jl-section-title">
              Everything runs through one ApplicationContext.
            </h2>
            <p className="jl-section-subtitle">
              It is the object Jetleaf builds at startup. The context holds the
              pod factory, the environment, the event bus, the lifecycle
              processor and the resource loader. When <code>ApplicationType</code>{' '}
              is <code>WEB</code>, it also owns the HTTP server. A CLI app uses
              the same context without one.
            </p>
            <p className="jl-section-subtitle">
              Pods are created and wired inside it. Profiles and properties come
              from its environment. Events, lifecycle hooks and shutdown are
              driven by it. Most code should use constructor injection, but at
              the edges you can retrieve pods, publish events, inspect
              definitions and close the context.
            </p>
            <ul className={styles.contextList}>
              {responsibilities.map(([title, body]) => (
                <li key={title}>
                  <strong>{title}</strong>
                  {body}
                </li>
              ))}
            </ul>
          </div>
          <div>
            <CodeWindow code={contextCode} filename="bin/main.dart" />
            <p className={styles.contextNote}>
              <code>JetleafApplication.run</code> returns a{' '}
              <code>ConfigurableApplicationContext</code>. In a web app it is a{' '}
              <code>ServerWebApplicationContext</code>, which exposes{' '}
              <code>getWebServer()</code>.
            </p>
          </div>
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
      <ApplicationContext />
      <QuickStart />
      <AotNote />
      <Packages />
      <DocsIndex />
      <CtaBand />
    </Layout>
  );
}
