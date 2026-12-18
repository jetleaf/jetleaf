import React from 'react';
import Link from '@docusaurus/Link';
import { ArrowRight } from 'lucide-react';
import MarketingPage, {
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';
import styles from './index.module.css';

const pillars = [
  {
    title: 'Jetleaf is Dart',
    body: 'Pure Dart, no separate runtime. Jetleaf runs on the Dart VM during development and compiles to a self-contained native executable for production. The same package works for a web service, a CLI tool or a worker.',
    to: '/docs/core-concepts/aot',
    link: 'How AOT compilation works',
  },
  {
    title: 'Jetleaf is flexible',
    body: 'At its core are Inversion of Control and dependency injection. Around that core you add only what you need: web, data, security, validation, scheduling, retry, caching, templating or monitoring. Ordinary Dart packages fit inside pods, so the framework does not fence you in.',
    to: '/docs/core-concepts/ioc-container',
    link: 'The IoC container',
  },
  {
    title: 'Jetleaf is productive',
    body: 'One container, one lifecycle and one configuration model. ApplicationType is detected from what you import, the jl CLI generates metadata and runs a resident VM, and the Project Builder scaffolds a working app in the browser.',
    to: '/docs/getting-started/cli',
    link: 'The jl CLI',
  },
  {
    title: 'Jetleaf is fast',
    body: 'Metadata is generated at build time, so startup does no scanning. The tree-shaker keeps only what your entry point reaches, and dart compile exe produces a small self-contained binary. jl dev keeps a warm VM for fast reloads.',
    to: '/docs/core-concepts/aot',
    link: 'AOT compilation',
  },
  {
    title: 'Jetleaf is secure',
    body: 'Dependencies are resolved and routes are registered before the application serves traffic, so wiring mistakes fail closed at startup. jetleaf_security adds authentication providers, JWT and OAuth2, filter chains, method security and modern password hashing. Secrets come from the environment, not source.',
    to: '/docs/ecosystem/security',
    link: 'Security reference',
  },
  {
    title: 'Jetleaf is supportive',
    body: 'Every feature has a reference page and a guide, the source is on GitHub, and packages are published on pub.dev. Questions and bug reports go to the issue tracker.',
    to: '/community',
    link: 'Community',
  },
];

const areas = [
  {
    title: 'Microservices',
    desc: 'Independently deployable services, with discovery, RPC and messaging from Dart packages.',
    to: '/platform/microservices',
  },
  {
    title: 'Event-driven',
    desc: 'In-process application events, plus broker clients when events must survive a restart.',
    to: '/platform/event-driven',
  },
  {
    title: 'Web',
    desc: 'Controllers, routing, request binding, responses, filters, uploads and error handling.',
    to: '/platform/web',
  },
  {
    title: 'Serverless',
    desc: 'Short-lived function entries that reuse the container without starting a server.',
    to: '/platform/serverless',
  },
  {
    title: 'Batch',
    desc: 'Finite data jobs with runners, exit codes, transactions, retries and scheduling.',
    to: '/platform/batch',
  },
  {
    title: 'Reactive',
    desc: "What Dart's async model gives you, what reactive streams add, and where the line is.",
    to: '/platform/reactive',
  },
  {
    title: 'AI',
    desc: 'Model SDKs, vector stores and prompt endpoints wired through the container.',
    to: '/platform/ai',
  },
  {
    title: 'Cloud',
    desc: 'External configuration, containers, provider SDKs and the twelve-factor basics.',
    to: '/platform/cloud',
  },
];

export default function Platform() {
  return (
    <MarketingPage
      title="Why Jetleaf"
      description="Why developers build on Jetleaf: a Dart application framework that is quick, easy and safe, with one container, AOT compilation and a package for every application type."
      eyebrow="Platform"
      heading="Why Jetleaf?"
      lead="Jetleaf makes Dart application development quicker, easier and safer. It focuses on speed, simplicity and productivity, and it compiles ahead of time instead of reflecting at runtime."
    >
      <PageSection>
        <div className={styles.pillars}>
          {pillars.map((pillar, index) => (
            <div key={pillar.title} className={styles.pillar}>
              <div className={styles.pillarHead}>
                <span className={styles.pillarNumber}>
                  {String(index + 1).padStart(2, '0')}
                </span>
                <h2 className={styles.pillarTitle}>{pillar.title}</h2>
              </div>
              <div className={styles.pillarBody}>
                <p>{pillar.body}</p>
                <Link to={pillar.to} className={styles.pillarLink}>
                  {pillar.link} <ArrowRight size={14} />
                </Link>
              </div>
            </div>
          ))}
        </div>
      </PageSection>

      <PageSection title="What Jetleaf can do">
        <div className={styles.areaList}>
          {areas.map((area, index) => (
            <Link key={area.title} to={area.to} className={styles.areaItem}>
              <span className={styles.areaNumber}>
                {String(index + 1).padStart(2, '0')}
              </span>
              <span className={styles.areaMain}>
                <span className={styles.areaTitle}>{area.title}</span>
                <span className={styles.areaDesc}>{area.desc}</span>
              </span>
              <ArrowRight size={15} className={styles.areaArrow} />
            </Link>
          ))}
        </div>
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
