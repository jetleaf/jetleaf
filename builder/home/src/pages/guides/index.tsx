import React, { useState } from 'react';
import Link from '@docusaurus/Link';
import { ArrowRight } from 'lucide-react';
import MarketingPage from '@site/src/components/MarketingPage';
import styles from './styles.module.css';

type Guide = {
  title: string;
  desc: string;
  to: string;
  tags: string[];
  time: string;
};

const guides: Guide[] = [
  {
    title: 'Build a blog API',
    desc: 'Entities, repositories, validated controllers, transactional services, error advice and migrations.',
    to: '/docs/guides/build-a-blog-api',
    tags: ['Web', 'Data'],
    time: '1h',
  },
  {
    title: 'Authentication and authorization',
    desc: 'Login, JWT access and refresh tokens, filter chains and method security.',
    to: '/docs/guides/authentication',
    tags: ['Security'],
    time: '45m',
  },
  {
    title: 'Deployment',
    desc: 'Profiles, secrets, logging, TLS, health checks, migrations and containers.',
    to: '/docs/guides/deployment',
    tags: ['Operations'],
    time: '30m',
  },
  {
    title: 'Scheduling tasks',
    desc: 'Enable scheduling and run a method every five seconds with @Scheduled.',
    to: '/guides/scheduling-tasks',
    tags: ['Scheduling'],
    time: '15m',
  },
];

const categories = ['All', 'Web', 'Data', 'Security', 'Operations', 'Scheduling'];
const times = ['All', '15m', '30m', '45m', '1h'];

function GuidesArt() {
  return (
    <svg
      className={styles.artSvg}
      viewBox="0 0 900 220"
      aria-hidden="true"
    >
      <rect
        x="120"
        y="40"
        width="190"
        height="140"
        className={styles.artCard}
        transform="rotate(-6 215 110)"
      />
      <rect x="355" y="28" width="190" height="152" className={styles.artCard} />
      <rect
        x="590"
        y="42"
        width="190"
        height="140"
        className={styles.artCardAccent}
        transform="rotate(5 685 112)"
      />

      {[0, 1, 2, 3].map((index) => (
        <line
          key={`mid-${index}`}
          x1="380"
          y1={62 + index * 22}
          x2={index === 0 ? 470 : 520}
          y2={62 + index * 22}
          className={styles.artLine}
        />
      ))}

      {[0, 1, 2].map((index) => (
        <line
          key={`accent-${index}`}
          x1="620"
          y1={78 + index * 22}
          x2={index === 0 ? 720 : 750}
          y2={78 + index * 22}
          className={styles.artLineDark}
        />
      ))}

      <circle cx="120" cy="190" r="6" className={styles.artDot} />
      <circle cx="810" cy="30" r="10" className={styles.artDot} />
      <path d="M40 180 L110 60" className={styles.artStroke} />
    </svg>
  );
}

export default function Guides() {
  const [category, setCategory] = useState('All');
  const [time, setTime] = useState('All');

  const filtered = guides.filter(
    (guide) =>
      (category === 'All' || guide.tags.includes(category)) &&
      (time === 'All' || guide.time === time),
  );

  return (
    <MarketingPage
      title="Guides"
      description="Task-focused guides for building, securing and deploying Jetleaf applications."
      heading="Guides"
      lead="Whatever you are building, these guides are meant to get you productive quickly. They use the current Jetleaf APIs and link back to the reference material they rely on."
    >
      <div className={styles.artBand}>
        <GuidesArt />
      </div>

      <div className={styles.layout}>
        <aside className={styles.filters}>
          <div className={styles.filterGroup}>
            <h2 className={styles.filterTitle}>Category</h2>
            <div className={styles.filterList}>
              {categories.map((item) => (
                <button
                  key={item}
                  type="button"
                  className={
                    category === item
                      ? `${styles.filterButton} ${styles.filterButtonActive}`
                      : styles.filterButton
                  }
                  onClick={() => setCategory(item)}
                >
                  {item}
                </button>
              ))}
            </div>
          </div>

          <div className={styles.filterGroup}>
            <h2 className={styles.filterTitle}>Estimated time</h2>
            <div className={styles.filterList}>
              {times.map((item) => (
                <button
                  key={item}
                  type="button"
                  className={
                    time === item
                      ? `${styles.filterButton} ${styles.filterButtonActive}`
                      : styles.filterButton
                  }
                  onClick={() => setTime(item)}
                >
                  {item}
                </button>
              ))}
            </div>
          </div>
        </aside>

        <div className={styles.results}>
          <div className={styles.resultHead}>
            <span className={styles.count}>{filtered.length} guides</span>
            {(category !== 'All' || time !== 'All') && (
              <button
                type="button"
                className={styles.clear}
                onClick={() => {
                  setCategory('All');
                  setTime('All');
                }}
              >
                Clear filters
              </button>
            )}
          </div>

          {filtered.length === 0 ? (
            <p className={styles.empty}>No guides match those filters.</p>
          ) : (
            <div className={styles.grid}>
              {filtered.map((guide) => (
                <Link key={guide.title} to={guide.to} className={styles.card}>
                  <div className={styles.cardTop}>
                    <div className={styles.tags}>
                      {guide.tags.map((tag) => (
                        <span key={tag} className={styles.tag}>
                          {tag}
                        </span>
                      ))}
                    </div>
                    <span className={styles.time}>{guide.time}</span>
                  </div>
                  <h2 className={styles.cardTitle}>{guide.title}</h2>
                  <p className={styles.cardDesc}>{guide.desc}</p>
                  <ArrowRight size={16} className={styles.cardArrow} />
                </Link>
              ))}
            </div>
          )}
        </div>
      </div>
    </MarketingPage>
  );
}
