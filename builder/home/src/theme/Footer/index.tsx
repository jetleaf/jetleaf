import React from 'react';
import Link from '@docusaurus/Link';
import useBaseUrl from '@docusaurus/useBaseUrl';
import useDocusaurusContext from '@docusaurus/useDocusaurusContext';
import { useThemeConfig } from '@docusaurus/theme-common';
import styles from './styles.module.css';

type FooterLinkItem = {
  label: string;
  to?: string;
  href?: string;
};

type FooterColumn = {
  title: string;
  items: FooterLinkItem[];
};

export default function Footer(): React.ReactElement | null {
  const { siteConfig } = useDocusaurusContext();
  const { footer } = useThemeConfig();
  const logoUrl = useBaseUrl('/img/logo.png');

  if (!footer) {
    return null;
  }

  const columns = (footer.links ?? []) as FooterColumn[];

  return (
    <footer className={styles.footer}>
      <div className={`jl-container ${styles.top}`}>
        <div className={styles.brand}>
          <Link to="/" className={styles.wordmark}>
            <img
              src={logoUrl}
              alt="Jetleaf logo"
              className={styles.logo}
              width={40}
              height={40}
            />
            <span>Jetleaf</span>
          </Link>
          <p className={styles.tagline}>{siteConfig.tagline}</p>
          <div className={styles.brandLinks}>
            <Link to="/docs/intro">Documentation</Link>
            <a href="https://github.com/jetleaf/jetleaf">GitHub</a>
            <a href="https://pub.dev/packages/jetleaf">pub.dev</a>
          </div>
        </div>
        <div className={styles.columns}>
          {columns.map((column) => (
            <div key={column.title} className={styles.column}>
              <h2 className={styles.columnTitle}>{column.title}</h2>
              <ul className={styles.list}>
                {column.items.map((item) => (
                  <li key={item.label}>
                    {'to' in item && item.to ? (
                      <Link to={item.to}>{item.label}</Link>
                    ) : (
                      <a href={item.href}>{item.label}</a>
                    )}
                  </li>
                ))}
              </ul>
            </div>
          ))}
        </div>
      </div>
      <div className={`jl-container ${styles.bottom}`}>
        <p>{footer.copyright}</p>
        <p className={styles.note}>Dart 3.9+ · No runtime reflection</p>
      </div>
    </footer>
  );
}
