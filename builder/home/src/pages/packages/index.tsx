import React from 'react';
import Link from '@docusaurus/Link';
import useBaseUrl from '@docusaurus/useBaseUrl';
import MarketingPage from '@site/src/components/MarketingPage';
import { descriptionOf, displayName, flattenGroups } from '@site/src/data/packages';
import { usePackageGroups } from '@site/src/data/usePackages';
import styles from './styles.module.css';

export default function Packages() {
  const logoUrl = useBaseUrl('/img/logo.png');
  const packages = flattenGroups(usePackageGroups());

  return (
    <MarketingPage
      title="Packages"
      description="Every Jetleaf package with its current version, grouped by what it does."
      heading="Packages"
      lead="From configuration to security, there is a Jetleaf package to help you build it. Start small and use just what you need. Jetleaf is modular by design."
    >
      <div className={styles.toolbar}>
        <span className={styles.count}>{packages.length} packages</span>
        <div className={styles.toolbarLinks}>
          <a href="https://pub.dev/packages?q=jetleaf">pub.dev</a>
          <a href="https://github.com/jetleaf/jetleaf">GitHub</a>
        </div>
      </div>

      <div className={styles.grid}>
        {packages.map((pkg) => (
          <Link
            key={pkg.name}
            to={`/packages/package/${pkg.name}`}
            className={styles.card}
          >
            <img
              src={logoUrl}
              alt=""
              className={styles.logo}
              width={44}
              height={44}
            />
            <div className={styles.cardBody}>
              <div className={styles.cardTop}>
                <h2 className={styles.name}>{displayName(pkg.name)}</h2>
                <span className={styles.group}>{pkg.group}</span>
              </div>
              <p className={styles.desc}>{descriptionOf(pkg)}</p>
              <span className={styles.version}>
                {pkg.latest.version}
                {pkg.versions.length > 1 && (
                  <span className={styles.versions}>
                    + {pkg.versions.length - 1} versions
                  </span>
                )}
              </span>
            </div>
          </Link>
        ))}
      </div>
    </MarketingPage>
  );
}
