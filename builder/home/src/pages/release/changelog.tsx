import React from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import Layout from '@theme/Layout';
import Markdown from '@site/src/components/Markdown';
import data from '@site/src/data/releases.json';
import styles from './styles.module.css';

type Release = {
  version: string;
  changelog: string;
};

const releases = data as unknown as { latest: string; versions: Release[] };

export default function Changelog() {
  const latest = releases.versions.find(
    (release) => release.version === releases.latest,
  );

  return (
    <Layout>
      <Head>
        <title>Jetleaf changelog</title>
        <meta
          name="description"
          content="The Jetleaf changelog, from the latest published package on pub.dev."
        />
      </Head>

      <main className={`jl-container ${styles.page}`}>
        <Link to="/release" className={styles.back}>
          ← All releases
        </Link>

        <header className={styles.header}>
          <h1 className={styles.title}>Changelog</h1>
          <p className={styles.lead}>
            The CHANGELOG shipped with Jetleaf {releases.latest} on pub.dev.
          </p>
        </header>

        <article className={styles.changelog}>
          <Markdown>{latest?.changelog ?? ''}</Markdown>
        </article>
      </main>
    </Layout>
  );
}
