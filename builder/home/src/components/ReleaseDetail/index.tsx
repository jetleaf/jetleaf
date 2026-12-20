import React from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import Layout from '@theme/Layout';
import Markdown from '@site/src/components/Markdown';
import data from '@site/src/data/releases.json';
import styles from './styles.module.css';

type Release = {
  version: string;
  published: string;
  sdk: string | null;
  dependencies: string[];
  readme: string;
  changelog: string;
};

const releases = data as unknown as { latest: string; versions: Release[] };

export default function ReleaseDetail({ version }: { version: string }) {
  const release = releases.versions.find((item) => item.version === version);

  if (!release) {
    return (
      <Layout>
        <main className={`jl-container ${styles.page}`}>
          <h1 className={styles.title}>Release not found</h1>
          <Link to="/release">All releases</Link>
        </main>
      </Layout>
    );
  }

  return (
    <Layout>
      <Head>
        <title>{`Jetleaf ${version}`}</title>
        <meta
          name="description"
          content={`The Jetleaf ${version} release, from the published pub.dev package.`}
        />
      </Head>

      <main className={`jl-container ${styles.page}`}>
        <Link to="/release" className={styles.back}>
          ← All releases
        </Link>

        <header className={styles.header}>
          <h1 className={styles.title}>Jetleaf {version}</h1>
          {version === releases.latest && (
            <span className={styles.latest}>[LATEST]</span>
          )}
          <span className={styles.date}>{release.published.slice(0, 10)}</span>
        </header>

        <dl className={styles.meta}>
          <div>
            <dt>Dart SDK</dt>
            <dd>{release.sdk ?? 'Dart'}</dd>
          </div>
          <div>
            <dt>Dependencies</dt>
            <dd>{release.dependencies.join(', ') || 'none'}</dd>
          </div>
          <div>
            <dt>Source</dt>
            <dd>
              <a
                href={`https://pub.dev/packages/jetleaf/versions/${version}`}
                target="_blank"
                rel="noreferrer"
              >
                pub.dev
              </a>
            </dd>
          </div>
        </dl>

        <article className={styles.readme}>
          <Markdown>{release.readme}</Markdown>
        </article>
      </main>
    </Layout>
  );
}
