import React from 'react';
import Link from '@docusaurus/Link';
import { ArrowRight } from 'lucide-react';
import useBaseUrl from '@docusaurus/useBaseUrl';
import MarketingPage, {
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';
import styles from './index.module.css';

type ArtKind = 'dart' | 'flexible' | 'productive' | 'fast' | 'secure' | 'supportive';

const pillars: Array<{
  title: string;
  art: ArtKind;
  body: string;
  to: string;
  link: string;
}> = [
  {
    title: 'Jetleaf is Dart',
    art: 'dart',
    body: 'Pure Dart, no separate runtime. Jetleaf runs on the Dart VM during development and compiles to a self-contained native executable for production. The same package works for a web service, a CLI tool or a worker. There is no JVM, no Node process and no FFI layer between your code and the framework.',
    to: '/docs/core-concepts/aot',
    link: 'How AOT compilation works',
  },
  {
    title: 'Jetleaf is flexible',
    art: 'flexible',
    body: 'At its core are Inversion of Control and dependency injection. Around that core you add only what you need: web, data, security, validation, scheduling, retry, caching, templating or monitoring. The web layer is optional, so a CLI app never imports it. Ordinary Dart packages fit inside pods, so the framework does not fence you in.',
    to: '/docs/core-concepts/ioc-container',
    link: 'The IoC container',
  },
  {
    title: 'Jetleaf is productive',
    art: 'productive',
    body: 'One container, one lifecycle and one configuration model. ApplicationType is detected from what you import, the jl CLI generates metadata and runs a resident VM, and the Project Builder scaffolds a working app in the browser. Annotations become generated registries, so you do not hand-write factories or invokers.',
    to: '/docs/getting-started/cli',
    link: 'The jl CLI',
  },
  {
    title: 'Jetleaf is fast',
    art: 'fast',
    body: 'Metadata is generated at build time, so startup does no scanning. The tree-shaker keeps only what your entry point reaches, and dart compile exe produces a small self-contained binary. jl dev keeps a warm VM for fast reloads, and the production server has no build tools to load.',
    to: '/docs/core-concepts/aot',
    link: 'AOT compilation',
  },
  {
    title: 'Jetleaf is secure',
    art: 'secure',
    body: 'Dependencies are resolved and routes are registered before the application serves traffic, so wiring mistakes fail closed at startup. jetleaf_security adds authentication providers, JWT and OAuth2, filter chains, method security and modern password hashing. Passwords use Argon2id, BCrypt or PBKDF2 through a delegating encoder. Secrets come from the environment, not source.',
    to: '/docs/ecosystem/security',
    link: 'Security reference',
  },
  {
    title: 'Jetleaf is supportive',
    art: 'supportive',
    body: 'Every feature has a reference page and a guide, the source is on GitHub, and packages are published on pub.dev. The docs include a blog API tutorial, an authentication guide and a deployment guide. Questions and bug reports go to the issue tracker.',
    to: '/community',
    link: 'Community',
  },
];

const areas = [
  {
    title: 'Event-driven',
    desc: 'In-process application events, plus broker clients when events must survive a restart.',
    to: '/event-driven',
  },
  {
    title: 'Web',
    desc: 'Controllers, routing, request binding, responses, filters, uploads and error handling.',
    to: '/web',
  },
  {
    title: 'Serverless',
    desc: 'Short-lived function entries that reuse the container without starting a server.',
    to: '/serverless',
  },
  {
    title: 'Batch',
    desc: 'Finite data jobs with runners, exit codes, transactions, retries and scheduling.',
    to: '/batch',
  },
  {
    title: 'Reactive',
    desc: "What Dart's async model gives you, what reactive streams add, and where the line is.",
    to: '/reactive',
  },
  {
    title: 'AI',
    desc: 'Model SDKs, vector stores and prompt endpoints wired through the container.',
    to: '/ai',
  },
  {
    title: 'Cloud',
    desc: 'External configuration, containers, provider SDKs and the twelve-factor basics.',
    to: '/cloud',
  },
];


function PillarArt({ kind }: { kind: ArtKind }) {
  const logoUrl = useBaseUrl('/img/logo.png');
  const dartUrl = useBaseUrl('/img/dart.svg');

  switch (kind) {
    case 'dart':
      return (
        <div className={styles.art}>
          <img src={logoUrl} alt="" className={styles.artLogo} />
          <span className={styles.artOperator}>+</span>
          <img src={dartUrl} alt="" className={styles.dartLogo} />
        </div>
      );
    case 'flexible':
      return (
        <div className={styles.art}>
          <div className={styles.blockGrid}>
            {Array.from({ length: 9 }).map((_, index) => (
              <span
                key={index}
                className={index === 4 ? styles.blockActive : styles.block}
              />
            ))}
          </div>
        </div>
      );
    case 'productive':
      return (
        <div className={styles.art}>
          <span className={styles.artMonogram}>jl</span>
          <span className={styles.artCheck}>✓</span>
        </div>
      );
    case 'fast':
      return (
        <div className={styles.art}>
          <svg viewBox="0 0 120 64" className={styles.chevrons} aria-hidden="true">
            <path d="M10 8 L38 32 L10 56" />
            <path d="M46 8 L74 32 L46 56" />
            <path d="M82 8 L110 32 L82 56" />
          </svg>
        </div>
      );
    case 'secure':
      return (
        <div className={styles.art}>
          <svg viewBox="0 0 64 72" className={styles.shield} aria-hidden="true">
            <path
              d="M32 2 L60 12 V36 C60 54 48 66 32 70 C16 66 4 54 4 36 V12 Z"
              className={styles.shieldBody}
            />
            <circle cx="32" cy="30" r="7" className={styles.shieldKey} />
            <rect x="29" y="34" width="6" height="14" className={styles.shieldKey} />
          </svg>
        </div>
      );
    case 'supportive':
      return (
        <div className={styles.art}>
          <svg viewBox="0 0 120 90" className={styles.network} aria-hidden="true">
            <line x1="22" y1="45" x2="60" y2="20" />
            <line x1="22" y1="45" x2="60" y2="70" />
            <line x1="60" y1="20" x2="98" y2="45" />
            <line x1="60" y1="70" x2="98" y2="45" />
            <circle cx="22" cy="45" r="8" />
            <circle cx="60" cy="20" r="8" />
            <circle cx="60" cy="70" r="8" />
            <circle cx="98" cy="45" r="8" />
          </svg>
        </div>
      );
  }
}

export default function Platform() {
  return (
    <MarketingPage
      title="Why Jetleaf"
      description="Why developers build on Jetleaf: a Dart application framework that is quick, easy and safe, with one container, AOT compilation and a package for every application type."
      heading="Why Jetleaf?"
      lead="Jetleaf makes Dart application development quicker, easier and safer. It focuses on speed, simplicity and productivity, and it compiles ahead of time instead of reflecting at runtime."
    >
      <PageSection>
        <div className={styles.pillars}>
          {pillars.map((pillar, index) => (
            <div key={pillar.title} className={styles.pillar}>
              <div className={styles.pillarLeft}>
                <div className={styles.pillarHead}>
                  <span className={styles.pillarNumber}>
                    {String(index + 1).padStart(2, '0')}
                  </span>
                  <h2 className={styles.pillarTitle}>{pillar.title}</h2>
                </div>
                <div className={styles.pillarCode}>
                  <PillarArt kind={pillar.art} />
                </div>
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
          {areas.map((area) => (
            <Link key={area.title} to={area.to} className={styles.areaItem}>
              <span className={styles.areaTitle}>{area.title}</span>
              <span className={styles.areaDesc}>{area.desc}</span>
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
