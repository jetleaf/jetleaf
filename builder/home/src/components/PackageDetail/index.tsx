import React, { useState } from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import useBaseUrl from '@docusaurus/useBaseUrl';
import Layout from '@theme/Layout';
import {
  descriptionOf,
  displayName,
  docsFor,
  flattenGroups,
  getPackage,
} from '@site/src/data/packages';
import { usePackageGroups } from '@site/src/data/usePackages';
import styles from './styles.module.css';

function formatDate(value: string): string {
  return value.slice(0, 10);
}

export default function PackageDetail({ packageName }: { packageName: string }) {
  const logoUrl = useBaseUrl('/img/logo.png');
  const [active, setActive] = useState('Overview');
  const packages = flattenGroups(usePackageGroups());
  const pkg = packages.find((item) => item.name === packageName) ?? getPackage(packageName);

  if (!pkg) {
    return (
      <Layout>
        <main className={`jl-container ${styles.layout}`}>
          <div className={styles.main}>
            <h1 className={styles.title}>Package not found</h1>
            <Link to="/packages">All packages</Link>
          </div>
        </main>
      </Layout>
    );
  }

  const pubspec = pkg.latest.pubspec;
  const dependencies = Object.keys(pubspec.dependencies ?? {});
  const repository = pubspec.repository;
  const versions = [...pkg.versions]
    .sort((a, b) => b.published.localeCompare(a.published))
    .slice(0, 12);

  return (
    <Layout>
      <Head>
        <title>{`${displayName(pkg.name)} · Jetleaf packages`}</title>
        <meta name="description" content={descriptionOf(pkg)} />
      </Head>
      <main className={`jl-container ${styles.layout}`}>
        <aside className={styles.sidebar}>
          <Link to="/packages" className={styles.allLink}>
            All packages
          </Link>
          <ul className={styles.navList}>
            {packages.map((item) => (
              <li key={item.name}>
                <Link
                  to={`/packages/package/${item.name}`}
                  className={
                    item.name === pkg.name
                      ? `${styles.navLink} ${styles.navLinkActive}`
                      : styles.navLink
                  }
                >
                  {displayName(item.name)}
                </Link>
              </li>
            ))}
          </ul>
        </aside>

        <div className={styles.main}>
          <header className={styles.header}>
            <img
              src={logoUrl}
              alt=""
              className={styles.logo}
              width={56}
              height={56}
            />
            <h1 className={styles.title}>{displayName(pkg.name)}</h1>
            <span className={styles.version}>{pkg.latest.version}</span>
            <div className={styles.headerLinks}>
              {repository && (
                <a href={repository} className={styles.iconLink}>
                  GitHub
                </a>
              )}
              <a
                href={`https://pub.dev/packages/${pkg.name}`}
                className={styles.iconLink}
              >
                pub.dev
              </a>
            </div>
          </header>

          <nav className={styles.tabs} role="tablist">
            {['Overview', 'Learn', 'Support', 'Versions'].map((tab) => (
              <button
                key={tab}
                type="button"
                role="tab"
                aria-selected={active === tab}
                className={
                  active === tab ? `${styles.tab} ${styles.tabActive}` : styles.tab
                }
                onClick={() => setActive(tab)}
              >
                {tab}
              </button>
            ))}
          </nav>

          {active === 'Overview' && (
          <section className={styles.section}>
            <p className={styles.description}>{descriptionOf(pkg)}</p>
            <dl className={styles.meta}>
              <div>
                <dt>Latest version</dt>
                <dd>{pkg.latest.version}</dd>
              </div>
              <div>
                <dt>Published</dt>
                <dd>{formatDate(pkg.latest.published)}</dd>
              </div>
              <div>
                <dt>SDK</dt>
                <dd>{pubspec.environment?.sdk ?? 'Dart'}</dd>
              </div>
              <div>
                <dt>Group</dt>
                <dd>{pkg.group}</dd>
              </div>
            </dl>

            {dependencies.length > 0 && (
              <>
                <h2 className={styles.subheading}>Dependencies</h2>
                <ul className={styles.chips}>
                  {dependencies.map((dependency) => (
                    <li key={dependency} className={styles.chip}>
                      {dependency}
                    </li>
                  ))}
                </ul>
              </>
            )}
          </section>

          )}
          {active === 'Learn' && (
          <section className={styles.section}>
            <h2 className={styles.subheading}>Learn</h2>
            <ul className={styles.links}>
              <li>
                <Link to={docsFor(pkg.name)}>Jetleaf documentation</Link>
              </li>
              <li>
                <a href={`https://pub.dev/documentation/${pkg.name}/latest/`}>
                  API reference on pub.dev
                </a>
              </li>
              <li>
                <Link to="/docs/getting-started/installation">
                  Installation and first application
                </Link>
              </li>
            </ul>
          </section>

          )}
          {active === 'Support' && (
          <section className={styles.section}>
            <h2 className={styles.subheading}>Support</h2>
            <ul className={styles.links}>
              <li>
                <a
                  href={
                    pubspec.issue_tracker ??
                    'https://github.com/jetleaf/jetleaf/issues'
                  }
                >
                  Issue tracker
                </a>
              </li>
              <li>
                <a href={repository ?? 'https://github.com/jetleaf/jetleaf'}>
                  Source repository
                </a>
              </li>
              <li>
                <Link to="/community">Community</Link>
              </li>
            </ul>
          </section>

          )}
          {active === 'Versions' && (
          <section className={styles.section}>
            <h2 className={styles.subheading}>Versions</h2>
            <ul className={styles.versionList}>
              {versions.map((version) => (
                <li key={version.version}>
                  <a
                    href={`https://pub.dev/packages/${pkg.name}/versions/${version.version}`}
                  >
                    {version.version}
                  </a>
                  <span>{formatDate(version.published)}</span>
                </li>
              ))}
            </ul>
            <p className={styles.more}>
              <a href={`https://pub.dev/packages/${pkg.name}/versions`}>
                All {pkg.versions.length} versions on pub.dev
              </a>
            </p>
          </section>
          )}
        </div>
      </main>
    </Layout>
  );
}
