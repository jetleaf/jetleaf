import React from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import useDocusaurusContext from '@docusaurus/useDocusaurusContext';
import Layout from '@theme/Layout';
import CodeWindow from '@site/src/components/CodeWindow';
import { ArrowRight, Terminal } from 'lucide-react';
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
            <Link className={styles.btnGhost} to="/docs/guides/build-a-blog-api">
              Build a blog API
            </Link>
          </div>
        </div>
        <div className={styles.heroVisual}>
          <div className={styles.heroCodeWrap}>
            <CodeWindow code={heroCode} filename="lib/task_controller.dart" />
          </div>
        </div>
      </div>
    </section>
  );
}

function DocsIndex() {
  return (
    <section className="jl-section">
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

function QuickStart() {
  return (
    <section className={`jl-section ${styles.archSection}`}>
      <div className="jl-container">
        <div className={styles.quickGrid}>
          <div>
            <h2 className="jl-section-title">Run it locally</h2>
            <p className="jl-section-subtitle">
              Add the packages, generate the build metadata, and start the app.
            </p>
            <div className={styles.quickLinks}>
              <Link className={styles.btnPrimary} to="/docs/getting-started/cli">
                jl CLI reference <ArrowRight size={16} />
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
    <section className="jl-section">
      <div className="jl-container">
        <div className={styles.aotGrid}>
          <div>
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
      <DocsIndex />
      <QuickStart />
      <AotNote />
      <CtaBand />
    </Layout>
  );
}
