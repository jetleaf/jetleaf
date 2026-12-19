import React, { useState } from 'react';
import useBaseUrl from '@docusaurus/useBaseUrl';
import MarketingPage from '@site/src/components/MarketingPage';
import { useStarterProjects } from '@site/src/data/useProjects';
import styles from './styles.module.css';

const uses = [
  {
    title: 'Templates',
    text: 'Copy one as the starting point for a real service.',
  },
  {
    title: 'Reference',
    text: 'See how one Jetleaf feature is wired in a working app.',
  },
  {
    title: 'Smoke tests',
    text: 'Exercise the framework end to end after an upgrade.',
  },
];

export default function Projects() {
  const logoUrl = useBaseUrl('/img/logo.png');
  const { projects, live, loading } = useStarterProjects();
  const [query, setQuery] = useState('');
  const [category, setCategory] = useState('All');

  const categories = [
    'All',
    ...Array.from(new Set(projects.map((project) => project.category))),
  ];

  const filtered = projects.filter((project) => {
    const matchesCategory =
      category === 'All' || project.category === category;
    const haystack =
      `${project.title} ${project.desc} ${project.packages.join(' ')}`.toLowerCase();
    const matchesQuery =
      query.trim() === '' || haystack.includes(query.toLowerCase());
    return matchesCategory && matchesQuery;
  });

  return (
    <MarketingPage
      title="Projects"
      description="Runnable Jetleaf starter projects: APIs, full-stack apps, event-driven systems, batch jobs and microservices, indexed from the starter repository."
      heading="Projects"
      lead="Runnable, production-shaped Jetleaf applications. Each one is a standalone project you can read, run or copy. The index is fetched from the starter repository, so new projects appear here."
    >
      <div className={styles.uses}>
        {uses.map((use) => (
          <div key={use.title} className={styles.use}>
            <strong className={styles.useTitle}>{use.title}</strong>
            <p className={styles.useText}>{use.text}</p>
          </div>
        ))}
      </div>

      <div className={styles.toolbar}>
        <span className={styles.count}>
          {projects.length} projects{loading ? ' · loading' : ''}
        </span>
        <input
          className={styles.search}
          type="search"
          placeholder="Search projects"
          value={query}
          onChange={(event) => setQuery(event.target.value)}
          aria-label="Search projects"
        />
        <a
          className={styles.repoLink}
          href="https://github.com/jetleaf/starter"
        >
          GitHub ↗
        </a>
      </div>

      <div className={styles.chips}>
        {categories.map((item) => (
          <button
            key={item}
            type="button"
            className={
              category === item
                ? `${styles.chip} ${styles.chipActive}`
                : styles.chip
            }
            onClick={() => setCategory(item)}
          >
            {item}
          </button>
        ))}
      </div>

      <div className={styles.grid}>
        {filtered.map((project) => (
          <a
            key={project.name}
            className={styles.card}
            href={`https://github.com/jetleaf/starter/tree/main/${project.name}`}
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
                <h2 className={styles.name}>{project.title}</h2>
                <span className={styles.category}>{project.category}</span>
              </div>
              <p className={styles.desc}>{project.desc}</p>
              <div className={styles.cardBottom}>
                <div className={styles.packages}>
                  {project.packages.map((pkg) => (
                    <span key={pkg} className={styles.package}>
                      {pkg}
                    </span>
                  ))}
                </div>
                <span className={styles.arrow} aria-hidden="true">
                  ↗
                </span>
              </div>
            </div>
          </a>
        ))}
      </div>

      {filtered.length === 0 && (
        <p className={styles.empty}>No projects match that search.</p>
      )}

      {!live && !loading && (
        <p className={styles.offline}>
          Showing the bundled catalogue. GitHub is unreachable right now.
        </p>
      )}
    </MarketingPage>
  );
}
