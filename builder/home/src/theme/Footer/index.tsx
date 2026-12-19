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

const socials = [
  {
    label: 'YouTube',
    href: 'https://youtube.com/@jetleaf',
    path: 'M23.5 6.2a3 3 0 0 0-2.1-2.1C19.5 3.5 12 3.5 12 3.5s-7.5 0-9.4.6A3 3 0 0 0 .5 6.2 31 31 0 0 0 0 12a31 31 0 0 0 .5 5.8 3 3 0 0 0 2.1 2.1c1.9.6 9.4.6 9.4.6s7.5 0 9.4-.6a3 3 0 0 0 2.1-2.1A31 31 0 0 0 24 12a31 31 0 0 0-.5-5.8ZM9.5 15.5v-7l6.3 3.5-6.3 3.5Z',
  },
  {
    label: 'TikTok',
    href: 'https://tiktok.com/@jetleaf',
    path: 'M16.5 2c.4 2.2 1.8 3.9 4 4.3v3a9 9 0 0 1-4-1v6.6a6.4 6.4 0 1 1-6.4-6.4c.3 0 .7 0 1 .1v3.2a3.3 3.3 0 1 0 2.3 3.1V2h3.1Z',
  },
  {
    label: 'X',
    href: 'https://x.com/jetleafframewrk',
    path: 'M18.9 2H22l-6.8 7.8L23.2 22h-6.3l-4.9-6.4L6.4 22H3.3l7.3-8.3L2.8 2h6.4l4.4 5.9L18.9 2Zm-1.1 18.1h1.7L7.2 3.8H5.4l12.4 16.3Z',
  },
  {
    label: 'LinkedIn',
    href: 'https://linkedin.com/company/jetleaf',
    path: 'M4.98 3.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5ZM3 9.5h4v11H3v-11Zm6.5 0h3.8v1.5h.1c.5-1 1.8-2 3.7-2 4 0 4.7 2.5 4.7 5.7v5.8h-4v-5.1c0-1.2 0-2.8-1.7-2.8s-2 1.3-2 2.7v5.2h-4v-11Z',
  },
];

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
        <div className={styles.bottomRight}>
          <a className={styles.email} href="mailto:jetleaf@hapnium.com">
            jetleaf@hapnium.com
          </a>
          <p className={styles.note}>Dart 3.9+ · No runtime reflection</p>
          <div className={styles.social} aria-label="Jetleaf on social media">
            {socials.map((social) => (
              <a
                key={social.label}
                href={social.href}
                className={styles.socialLink}
                aria-label={social.label}
                title={social.label}
                target="_blank"
                rel="noreferrer"
              >
                <svg
                  viewBox="0 0 24 24"
                  className={styles.socialIcon}
                  fill="currentColor"
                  aria-hidden="true"
                >
                  <path d={social.path} />
                </svg>
              </a>
            ))}
          </div>
        </div>
      </div>
    </footer>
  );
}
