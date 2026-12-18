import React from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import Layout from '@theme/Layout';
import CodeWindow from '@site/src/components/CodeWindow';
import { getGuide } from '@site/src/data/guides';
import styles from './styles.module.css';

function Inline({ text }: { text: string }) {
  return (
    <>
      {text.split('`').map((part, index) =>
        index % 2 === 1 ? (
          <code key={index}>{part}</code>
        ) : (
          <React.Fragment key={index}>{part}</React.Fragment>
        ),
      )}
    </>
  );
}

export default function GuideArticle({ slug }: { slug: string }) {
  const guide = getGuide(slug);

  if (!guide) {
    return (
      <Layout>
        <main className={`jl-container ${styles.page}`}>
          <h1 className={styles.title}>Guide not found</h1>
          <Link to="/guides">All guides</Link>
        </main>
      </Layout>
    );
  }

  return (
    <Layout>
      <Head>
        <title>{`${guide.title} · Jetleaf guides`}</title>
        <meta name="description" content={guide.desc} />
      </Head>

      <main className={`jl-container ${styles.page}`}>
        <Link to="/guides" className={styles.back}>
          ← All guides
        </Link>

        <header className={styles.header}>
          <div className={styles.tags}>
            {guide.tags.map((tag) => (
              <span key={tag} className={styles.tag}>
                {tag}
              </span>
            ))}
          </div>
          <h1 className={styles.title}>{guide.title}</h1>
          <p className={styles.lead}>{guide.desc}</p>
          <div className={styles.meta}>
            <span>About {guide.time}</span>
            <span>{guide.level}</span>
          </div>
        </header>

        <div className={styles.layout}>
          <article className={styles.content}>
            {guide.sections.map((section) => (
              <React.Fragment key={section.id}>
                <h2 id={section.id}>{section.title}</h2>
                {section.body.map((paragraph) => (
                  <p key={paragraph}>
                    <Inline text={paragraph} />
                  </p>
                ))}
                {section.code && (
                  <CodeWindow
                    code={section.code.code}
                    language={section.code.language}
                    filename={section.code.filename}
                  />
                )}
                {section.table && (
                  <table className={styles.table}>
                    <thead>
                      <tr>
                        {section.table.head.map((cell) => (
                          <th key={cell}>{cell}</th>
                        ))}
                      </tr>
                    </thead>
                    <tbody>
                      {section.table.rows.map((row, rowIndex) => (
                        <tr key={rowIndex}>
                          {row.map((cell, cellIndex) => (
                            <td key={cellIndex}>{cell}</td>
                          ))}
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
                {section.note && (
                  <div className={styles.note}>
                    <Inline text={section.note} />
                  </div>
                )}
              </React.Fragment>
            ))}
          </article>

          <aside className={styles.aside}>
            <h2 className={styles.asideTitle}>On this page</h2>
            <ul className={styles.toc}>
              {guide.sections.map((section) => (
                <li key={section.id}>
                  <a href={`#${section.id}`}>{section.title}</a>
                </li>
              ))}
            </ul>
            {guide.needs && guide.needs.length > 0 && (
              <>
                <h2 className={styles.asideTitle}>What you need</h2>
                <ul className={styles.needList}>
                  {guide.needs.map((need) => (
                    <li key={need}>{need}</li>
                  ))}
                </ul>
              </>
            )}
            <h2 className={styles.asideTitle}>Tags</h2>
            <ul className={styles.needList}>
              {guide.tags.map((tag) => (
                <li key={tag}>{tag}</li>
              ))}
              <li>{guide.time}</li>
              <li>{guide.level}</li>
            </ul>
          </aside>
        </div>

        <footer className={styles.footer}>
          <Link to="/guides" className={styles.next}>
            All guides
          </Link>
          {guide.seeAlso.map((link) => (
            <Link key={link.to} to={link.to} className={styles.next}>
              {link.label} →
            </Link>
          ))}
        </footer>
      </main>
    </Layout>
  );
}
