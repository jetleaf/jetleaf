import React from 'react';
import Link from '@docusaurus/Link';
import useBaseUrl from '@docusaurus/useBaseUrl';
import { ArrowRight } from 'lucide-react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage from '@site/src/components/MarketingPage';
import styles from './styles.module.css';

const sharedCode = `
class Article {
  final String id;
  final String title;
  
  @JsonField()
  final String slug;

  const Article({
    required this.id,
    required this.title,
    required this.slug,
  });

  factory Article.fromJson(Map<String, Object?> json) => Article(
        id: json['id'] as String,
        title: json['title'] as String,
        slug: json['slug'] as String,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'slug': slug,
      };
}
`;

const workspaceCode = `
workspace/
├── shared/    # pure Dart: no dart:io, no Flutter
├── server/    # Jetleaf
└── app/       # Flutter
`;

function SharingDiagram() {
  return (
    <svg
      className={styles.diagram}
      viewBox="0 0 700 260"
      role="img"
      aria-label="A shared pure Dart package used by a Jetleaf API and a Flutter app"
    >
      <line x1="200" y1="128" x2="270" y2="128" className={styles.hubLine} />
      <line x1="430" y1="128" x2="500" y2="128" className={styles.hubLine} />

      <rect x="30" y="100" width="170" height="56" className={styles.hubNode} />
      <text x="115" y="124" textAnchor="middle" className={styles.hubText}>
        Jetleaf API
      </text>
      <text x="115" y="141" textAnchor="middle" className={styles.hubSub}>
        dart:io, server
      </text>

      <rect x="270" y="95" width="160" height="66" className={styles.hubCore} />
      <text x="350" y="122" textAnchor="middle" className={styles.hubCoreText}>
        shared/
      </text>
      <text
        x="350"
        y="140"
        textAnchor="middle"
        className={`${styles.hubSub} ${styles.hubCoreSub}`}
      >
        pure Dart
      </text>

      <rect x="500" y="100" width="170" height="56" className={styles.hubNode} />
      <text x="585" y="124" textAnchor="middle" className={styles.hubText}>
        Flutter app
      </text>
      <text x="585" y="141" textAnchor="middle" className={styles.hubSub}>
        widgets, plugins
      </text>
    </svg>
  );
}

export default function DartAndFlutter() {
  const logoUrl = useBaseUrl('/img/logo.png');
  const dartUrl = useBaseUrl('/img/dart.svg');
  const flutterUrl = useBaseUrl('/img/flutter.svg');

  return (
    <MarketingPage
      title="Dart and Flutter"
      description="Share models, DTOs, validation and pure Dart between a Jetleaf API and a Flutter app."
      heading="One language, two targets."
      lead="A Jetleaf API and a Flutter app are both Dart. Share the parts that are language, not platform: models, DTOs, validation, pure services and API contracts."
    >
      <div className={styles.section}>
        <h2 className={styles.sectionHeading}>Where does it go?</h2>
        <div className={styles.decision}>
          <div className={styles.decisionStep}>
            <p className={styles.decisionText}>
              <span className={styles.decisionNumber}>01</span>
              Imports Flutter, a widget or a plugin?
            </p>
            <span className={styles.decisionOutcome}>
              <span className={`${styles.outcomeDot} ${styles.outcomeApp}`} />
              app/
            </span>
          </div>
          <div className={styles.decisionStep}>
            <p className={styles.decisionText}>
              <span className={styles.decisionNumber}>02</span>
              Imports dart:io, a database or a Jetleaf package?
            </p>
            <span className={styles.decisionOutcome}>
              <span className={`${styles.outcomeDot} ${styles.outcomeServer}`} />
              server/
            </span>
          </div>
          <div className={styles.decisionStep}>
            <p className={styles.decisionText}>
              <span className={styles.decisionNumber}>03</span>
              Needs neither?
            </p>
            <span className={styles.decisionOutcome}>
              <span className={`${styles.outcomeDot} ${styles.outcomeShared}`} />
              shared/
            </span>
          </div>
        </div>
      </div>

      <div className={styles.section}>
        <h2 className={styles.sectionHeading}>One shared package, two runtimes</h2>
        <p className={styles.sectionText}>
          Keep a package that depends on neither side. The server and the app
          both depend on it, so a change to a model breaks both builds at once
          instead of drifting apart.
        </p>
        <SharingDiagram />
      </div>

      <div className={styles.section}>
        <div className={styles.shareGrid}>
          <div className={styles.shareColumn}>
            <h2 className={styles.shareTitle}>Share</h2>
            <ul className={styles.shareList}>
              <li>Models and DTOs with fromJson and toJson</li>
              <li>Validation rules written in plain Dart</li>
              <li>The API contract and error envelope</li>
              <li>Pure business logic: pricing, parsing, formatting</li>
              <li>Enums, constants and route names</li>
              <li>A platform-agnostic API client</li>
            </ul>
          </div>
          <div className={styles.shareColumn}>
            <h2 className={styles.shareTitle}>Keep apart</h2>
            <ul className={styles.shareList}>
              <li>Controllers, repositories, database clients and security config</li>
              <li>Widgets, themes and navigation</li>
              <li>Anything importing dart:io or dart:html</li>
              <li>Flutter plugins and platform channels</li>
              <li>Server-only packages</li>
            </ul>
          </div>
        </div>
      </div>

      <div className={styles.split}>
        <div>
          <h2 className={styles.sectionHeading}>Share the model</h2>
          <p className={styles.sectionText}>
            A plain Dart class with no framework imports works on both sides.
            The server maps it from a request, the app maps it from a response,
            and the JSON shape is defined once.
          </p>
        </div>
        <CodeWindow code={sharedCode} filename="shared/lib/article.dart" />
      </div>

      <div className={`${styles.split} ${styles.splitReverse}`}>
        <CodeWindow code={workspaceCode} language="bash" filename="workspace layout" />
        <div>
          <h2 className={styles.sectionHeading}>Keep the dependency direction</h2>
          <p className={styles.sectionText}>
            shared depends on nothing of yours. server and app depend on shared.
            Never let shared import Jetleaf or Flutter, or it stops being
            shareable.
          </p>
          <Link className={styles.link} to="/docs/getting-started/project-structure">
            Project structure <ArrowRight size={14} />
          </Link>
        </div>
      </div>

      <div className={styles.ruleSection}>
        <p className={styles.ruleText}>
          The rule: shared code must not know which side it is on. If it needs a
          database, a file system, a widget or a plugin, it belongs to the server
          or the app.
        </p>
      </div>

      <div className={styles.dartBand}>
        <div className={styles.dartLogos}>
          <span className={styles.logoPlate}>
            <img src={logoUrl} alt="Jetleaf" className={styles.dartLogo} />
          </span>
          <span className={styles.logoPlate}>
            <img src={dartUrl} alt="Dart" className={styles.dartLogo} />
          </span>
          <span className={styles.logoPlate}>
            <img src={flutterUrl} alt="Flutter" className={styles.dartLogo} />
          </span>
        </div>
        <p className={styles.dartText}>
          One language from the server to the screen. The shared package is the
          part that belongs to both.
        </p>
      </div>

      <div className={styles.actions}>
        <Link className={styles.primaryAction} to="/docs/getting-started/installation">
          Get started <ArrowRight size={15} />
        </Link>
        <Link className={styles.secondaryAction} to="/packages">
          Packages
        </Link>
      </div>
    </MarketingPage>
  );
}
