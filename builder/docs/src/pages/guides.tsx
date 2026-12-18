import React from 'react';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

const guides = [
  {
    title: 'Build a blog API',
    description:
      'Build the full stack: entities, repositories, transactions, validated controllers, error advice, serialization and migrations.',
    to: '/docs/guides/build-a-blog-api',
  },
  {
    title: 'Authentication and authorization',
    description:
      'Add username and password login, JWT access and refresh tokens, separate filter chains and method security.',
    to: '/docs/guides/authentication',
  },
  {
    title: 'Deployment',
    description:
      'Profiles, secrets, logging, TLS, health checks, migrations, containers and CI for production.',
    to: '/docs/guides/deployment',
  },
];

export default function Guides() {
  return (
    <MarketingPage
      title="Guides"
      description="Task-focused guides for building, securing and deploying Jetleaf applications."
      eyebrow="Guides"
      heading="Follow a task from start to finish."
      lead="Guides are longer than reference pages. Each one builds something real and links back to the concepts it uses."
    >
      <PageSection title="Available now">
        <CardGrid>
          {guides.map((guide) => (
            <Card key={guide.to} title={guide.title} to={guide.to}>
              {guide.description}
            </Card>
          ))}
        </CardGrid>
      </PageSection>

      <PageSection title="More are on the way">
        <p>
          Testing, performance and a Spring migration guide are next. If you
          need a guide that is not here, open an issue and describe the task.
        </p>
        <NextLinks
          links={[
            { label: 'Documentation', to: '/docs/intro' },
            { label: 'Packages', to: '/packages' },
          ]}
        />
        <p>
          <a href="https://github.com/jetleaf/jetleaf/issues">
            Request a guide on GitHub
          </a>
        </p>
      </PageSection>
    </MarketingPage>
  );
}
