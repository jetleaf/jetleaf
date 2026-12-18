import React, { useEffect, useState } from 'react';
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

const showcase = {
  web: {
    label: 'ApplicationType.WEB',
    filename: 'lib/main.dart',
    text: 'Controllers, filters, uploads, views and an outbound REST client on an embedded server.',
    code: webShowcaseCode,
    items: [
      'REST controllers and mapping annotations',
      'Request binding and content negotiation',
      'JTL views and RestClient',
    ],
  },
  cli: {
    label: 'ApplicationType.NONE',
    filename: 'bin/main.dart',
    text: 'Runners receive parsed arguments, injected dependencies and a process exit code. No server is started.',
    code: cliShowcaseCode,
    items: [
      'CommandLineRunner and ApplicationRunner',
      'ExitCodeGenerator and process exit',
      'Scheduled, retryable and data-backed jobs',
    ],
  },
};

const diagramNodes = [
  { label: 'Pod factory', x: 90, y: 40 },
  { label: 'Environment', x: 280, y: 24 },
  { label: 'Event bus', x: 470, y: 40 },
  { label: 'Lifecycle', x: 70, y: 170 },
  { label: 'Resources', x: 490, y: 170 },
  { label: 'Runners', x: 90, y: 300 },
  { label: 'Exit codes', x: 470, y: 300 },
  { label: 'Conversion', x: 280, y: 316 },
];

function useTypedCode(code: string) {
  const [text, setText] = useState('');

  useEffect(() => {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      setText(code);
      return;
    }

    setText('');
    let index = 0;
    const timer = setInterval(() => {
      index = Math.min(code.length, index + 3);
      setText(code.slice(0, index));
      if (index >= code.length) {
        clearInterval(timer);
      }
    }, 16);

    return () => clearInterval(timer);
  }, [code]);

  return text;
}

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
  const [active, setActive] = useState<'web' | 'cli'>('web');
  const current = showcase[active];
  const typed = useTypedCode(current.code);

  return (
    <section className={styles.showcaseSection}>
      <div className="jl-container">
        <div className={styles.showcaseTop}>
          <h2 className={styles.showcaseHeading}>
            One framework. Two ways to run it.
          </h2>
          <div className={styles.showcaseTabs} role="tablist" aria-label="Application types">
            {(['web', 'cli'] as const).map((type) => (
              <button
                key={type}
                type="button"
                role="tab"
                aria-selected={active === type}
                className={
                  active === type
                    ? `${styles.showcaseTab} ${styles.showcaseTabActive}`
                    : styles.showcaseTab
                }
                onClick={() => setActive(type)}
              >
                {type.toUpperCase()}
              </button>
            ))}
          </div>
        </div>

        <article
          key={active}
          className={
            active === 'web'
              ? `${styles.showcasePanel} ${styles.showcasePanelWeb}`
              : `${styles.showcasePanel} ${styles.showcasePanelCli}`
          }
        >
          <div className={styles.showcaseHead}>
            <span className={styles.showcaseLabel}>{current.label}</span>
            <span className={styles.showcaseLive}>
              <span className={styles.liveDot} /> live preview
            </span>
          </div>
          <p className={styles.showcaseText}>{current.text}</p>
          <CodeWindow code={typed} filename={current.filename} />
          <ul className={styles.showcaseList}>
            {current.items.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </article>
      </div>
    </section>
  );
}

function ContextDiagram() {
  const cx = 280;
  const cy = 170;

  return (
    <svg
      className={styles.diagram}
      viewBox="0 0 560 360"
      role="img"
      aria-label="ApplicationContext manages pods, environment, events, lifecycle, resources, runners, exit codes and conversion"
    >
      {diagramNodes.map((node) => (
        <line
          key={node.label}
          x1={cx}
          y1={cy}
          x2={node.x}
          y2={node.y}
          className={styles.diagramLine}
        />
      ))}
      {diagramNodes.map((node) => (
        <g key={node.label}>
          <rect
            x={node.x - 55}
            y={node.y - 15}
            width="110"
            height="30"
            className={styles.diagramNode}
          />
          <text
            x={node.x}
            y={node.y + 4}
            textAnchor="middle"
            className={styles.diagramText}
          >
            {node.label}
          </text>
        </g>
      ))}
      <rect
        x={cx - 85}
        y={cy - 30}
        width="170"
        height="60"
        className={styles.diagramCore}
      />
      <text
        x={cx}
        y={cy + 5}
        textAnchor="middle"
        className={styles.diagramCoreText}
      >
        ApplicationContext
      </text>
    </svg>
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
              bus, lifecycle and resources. It creates and wires pods, reads
              profiles and properties, publishes events and runs hooks.
              Constructor injection covers most code; the context is for entry
              points, runners, tests and integration code.
            </p>
            <Link className={styles.contextLink} to="/docs/core-concepts/ioc-container">
              The IoC container <ArrowRight size={15} />
            </Link>
          </div>
          <ContextDiagram />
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
        <div className={styles.ctaTop}>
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

        <div className={styles.ctaDocs}>
          <div className={styles.ctaDocsHead}>
            <span className={styles.ctaDocsLabel}>Documentation</span>
            <Link to="/packages" className={styles.ctaDocsAll}>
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
      <CtaBand />
    </Layout>
  );
}
