import React from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import Layout from '@theme/Layout';
import data from '@site/src/data/releases.json';
import styles from './styles.module.css';

type Release = {
  version: string;
  published: string;
  sdk: string | null;
  dependencies: string[];
};

const releases = data as unknown as { latest: string; versions: Release[] };

export default function ReleaseIndex() {
  return (
    <Layout>
      <Head>
        <title>Jetleaf releases</title>
        <meta
          name="description"
          content="Every published version of the Jetleaf package, newest first, with the latest release marked."
        />
      </Head>

      <main className={`jl-container ${styles.page}`}>
        <header className={styles.header}>
          <h1 className={styles.title}>Releases</h1>
          <p className={styles.lead}>
            Every published version of the Jetleaf package, newest first. Open
            a version to read its README as published on pub.dev.
          </p>
          <div className={styles.actions}>
            <Link to="/release/changelog" className={styles.primaryAction}>
              Changelog
            </Link>
            <a
              href="https://pub.dev/packages/jetleaf/versions"
              className={styles.secondaryAction}
              target="_blank"
              rel="noreferrer"
            >
              pub.dev
            </a>
          </div>
        </header>

        <ol className={styles.list}>
          {releases.versions.map((release) => (
            <li key={release.version} className={styles.item}>
              <Link
                to={`/release/${encodeURIComponent(release.version)}`}
                className={styles.version}
              >
                {release.version}
              </Link>
              {release.version === releases.latest && (
                <span className={styles.latest}>[LATEST]</span>
              )}
              <span className={styles.date}>{release.published.slice(0, 10)}</span>
              {release.sdk && <span className={styles.sdk}>SDK {release.sdk}</span>}
            </li>
          ))}
        </ol>
      </main>
    </Layout>
  );
}
