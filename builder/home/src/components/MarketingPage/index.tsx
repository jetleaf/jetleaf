import React, { type ReactNode } from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import Layout from '@theme/Layout';
import styles from './styles.module.css';

type PageProps = {
  title: string;
  description: string;
  eyebrow: string;
  heading: string;
  lead: string;
  children: ReactNode;
};

export default function MarketingPage({
  title,
  description,
  eyebrow,
  heading,
  lead,
  children,
}: PageProps) {
  return (
    <Layout>
      <Head>
        <title>{title}</title>
        <meta name="description" content={description} />
      </Head>
      <header className={styles.hero}>
        <div className={styles.heroArt} aria-hidden="true" />
        <div className={`jl-container ${styles.heroInner}`}>
          <span className={styles.eyebrow}>{eyebrow}</span>
          <h1 className={styles.heading}>{heading}</h1>
          <p className={styles.lead}>{lead}</p>
        </div>
      </header>
      <div className={`jl-container ${styles.body}`}>{children}</div>
    </Layout>
  );
}

export function PageSection({
  title,
  children,
}: {
  title?: string;
  children: ReactNode;
}) {
  return (
    <section className={styles.section}>
      {title && <h2 className={styles.sectionTitle}>{title}</h2>}
      {children}
    </section>
  );
}

export function CardGrid({
  children,
  columns = 3,
}: {
  children: ReactNode;
  columns?: 2 | 3;
}) {
  return (
    <div className={columns === 2 ? `${styles.grid} ${styles.gridTwo}` : styles.grid}>
      {children}
    </div>
  );
}

export function Card({
  title,
  to,
  href,
  children,
}: {
  title: string;
  to?: string;
  href?: string;
  children: ReactNode;
}) {
  const content = (
    <>
      <h3 className={styles.cardTitle}>{title}</h3>
      <div className={styles.cardBody}>{children}</div>
    </>
  );

  if (to) {
    return (
      <Link to={to} className={styles.card}>
        {content}
      </Link>
    );
  }

  if (href) {
    return (
      <a href={href} className={styles.card}>
        {content}
      </a>
    );
  }

  return <div className={styles.card}>{content}</div>;
}

export function NextLinks({
  links,
}: {
  links: Array<{ label: string; to: string }>;
}) {
  return (
    <div className={styles.nextLinks}>
      {links.map((link) => (
        <Link key={link.to} to={link.to} className={styles.nextLink}>
          {link.label} <span aria-hidden="true">→</span>
        </Link>
      ))}
    </div>
  );
}
