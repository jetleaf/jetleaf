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

const aotCode = `
MaterializedLibrary.registerNamedConstructor('GreeterService', ([args]) {
  return GreeterService();
});

MaterializedLibrary.registerMethod('GreeterService.greet', (instance, args) {
  final greeter = instance as GreeterService;
  return greeter.greet(args.getPositionalArguments()[0] as String);
});
`;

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

const hubNodes = [
  'Pod factory',
  'Environment',
  'Event bus',
  'Lifecycle',
  'Resources',
  'HTTP server',
  'Runners',
  'Exit codes',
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
    <section className={styles.showcaseSection}>
      <div className="jl-container">
        <h2 className={styles.showcaseHeading}>
          One framework. Two ways to run it.
        </h2>
        <div className={styles.showcaseSplit}>
          <article className={`${styles.showcasePanel} ${styles.showcasePanelWeb}`}>
            <div className={styles.showcaseHead}>
              <span className={styles.showcaseWord}>WEB</span>
              <span className={styles.showcaseLabel}>ApplicationType.WEB</span>
            </div>
            <p className={styles.showcaseText}>
              Controllers, filters, uploads, views and an outbound REST client
              on an embedded server.
            </p>
            <CodeWindow code={webShowcaseCode} filename="lib/main.dart" />
            <ul className={styles.showcaseList}>
              <li>REST controllers and mapping annotations</li>
              <li>Request binding and content negotiation</li>
              <li>JTL views and RestClient</li>
            </ul>
          </article>

          <article className={`${styles.showcasePanel} ${styles.showcasePanelCli}`}>
            <div className={styles.showcaseHead}>
              <span className={styles.showcaseWord}>CLI</span>
              <span className={styles.showcaseLabel}>ApplicationType.NONE</span>
            </div>
            <p className={styles.showcaseText}>
              Runners receive parsed arguments, injected dependencies and a
              process exit code. No server is started.
            </p>
            <CodeWindow code={cliShowcaseCode} filename="bin/main.dart" />
            <ul className={styles.showcaseList}>
              <li>CommandLineRunner and ApplicationRunner</li>
              <li>ExitCodeGenerator and process exit</li>
              <li>Scheduled, retryable and data-backed jobs</li>
            </ul>
          </article>
        </div>
      </div>
    </section>
  );
}

function ApplicationContext() {
  return (
    <section className={styles.contextSection}>
      <div className="jl-container">
        <div className={styles.contextLayout}>
          <div>
            <h2 className={styles.contextHeading}>
              Everything runs through one context.
            </h2>
            <p className={styles.contextText}>
              The ApplicationContext holds the pod factory, environment, event
              bus, lifecycle and resources. It owns the HTTP server when
              ApplicationType is WEB and runs your entry point when it is not.
              Constructor injection covers most code; the context is for entry
              points, runners, tests and integration code.
            </p>
            <Link className={styles.contextLink} to="/docs/core-concepts/ioc-container">
              The IoC container <ArrowRight size={15} />
            </Link>
          </div>
          <div className={styles.hub} aria-label="What the ApplicationContext manages">
            <div className={styles.hubGrid}>
              {hubNodes.slice(0, 4).map((node) => (
                <span key={node}>{node}</span>
              ))}
              <div className={styles.hubCore}>ApplicationContext</div>
              {hubNodes.slice(4).map((node) => (
                <span key={node}>{node}</span>
              ))}
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}

function AotNote() {
  return (
    <section className={styles.aotBand}>
      <div className={`jl-container ${styles.aotBandInner}`}>
        <div>
          <h2 className={styles.aotHeading}>Why there is no reflection.</h2>
          <p className={styles.aotText}>
            Dart native executables cannot use <code>dart:mirrors</code>, and
            reflection defeats tree-shaking. <code>jl build</code> reads your
            source with the Dart analyzer and writes ordinary Dart registries:
            constructor calls, field setters, method invokers and route tables.
            Your app imports that code, so every reachable declaration stays in
            the binary.
          </p>
          <Link className={styles.aotLink} to="/docs/core-concepts/aot">
            How AOT compilation works <ArrowRight size={15} />
          </Link>
        </div>
        <CodeWindow code={aotCode} filename="lib/_jetleaf/main/registry.g.dart" />
      </div>
    </section>
  );
}

function DocsIndex() {
  return (
    <section className={styles.docsSection}>
      <div className="jl-container">
        <div className={styles.docsHead}>
          <h2 className={styles.docsHeading}>Documentation</h2>
          <Link to="/packages" className={styles.docsAll}>
            All packages <ArrowRight size={14} />
          </Link>
        </div>
        <div className={styles.docsList}>
          {docLinks.map((doc, index) => (
            <Link key={doc.title} to={doc.to} className={styles.docsRow}>
              <span className={styles.docsIndex}>
                {String(index + 1).padStart(2, '0')}
              </span>
              <span className={styles.docsRowMain}>
                <span className={styles.docsRowTitle}>{doc.title}</span>
                <span className={styles.docsRowDesc}>{doc.desc}</span>
              </span>
              <ArrowRight size={16} className={styles.docsArrow} />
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
      <AotNote />
      <DocsIndex />
      <CtaBand />
    </Layout>
  );
}
