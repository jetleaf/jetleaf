import type { SidebarsConfig } from '@docusaurus/plugin-content-docs';

const sidebars: SidebarsConfig = {
  docs: [
    'intro',
    {
      type: 'category',
      label: 'Getting Started',
      link: { type: 'doc', id: 'getting-started/installation' },
      items: [
        'getting-started/installation',
        'getting-started/first-application',
        'getting-started/project-structure',
        'getting-started/cli',
      ],
    },
    {
      type: 'category',
      label: 'Core Concepts',
      link: { type: 'doc', id: 'core-concepts/ioc-container' },
      items: [
        'core-concepts/ioc-container',
        'core-concepts/dependency-injection',
        'core-concepts/components-and-scanning',
        'core-concepts/configuration',
        'core-concepts/lifecycle',
        'core-concepts/events',
        'core-concepts/aot',
        'core-concepts/hot-reload',
      ],
    },
    {
      type: 'category',
      label: 'Web',
      link: { type: 'doc', id: 'web/overview' },
      items: [
        'web/overview',
        'web/controllers',
        'web/request-handling',
        'web/responses',
        'web/middleware',
        'web/error-handling',
        'web/rest-client',
        'web/views-and-templates',
        'web/multipart',
      ],
    },
    {
      type: 'category',
      label: 'Data',
      link: { type: 'doc', id: 'data/overview' },
      items: [
        'data/overview',
        'data/entities',
        'data/repositories',
        'data/queries',
        'data/transactions',
        'data/migrations',
        'data/dialects',
        'data/mongodb',
      ],
    },
    {
      type: 'category',
      label: 'Security',
      link: { type: 'doc', id: 'security/overview' },
      items: [
        'security/overview',
      ],
    },
    {
      type: 'category',
      label: 'Ecosystem',
      link: { type: 'doc', id: 'ecosystem/index' },
      items: [
        'ecosystem/index',
        'ecosystem/jetson',
        'ecosystem/jtl',
        'ecosystem/scheduling',
        'ecosystem/retry',
        'ecosystem/validation',
        'ecosystem/resource',
        'ecosystem/actuator',
      ],
    },
    {
      type: 'category',
      label: 'Guides',
      link: { type: 'doc', id: 'guides/build-a-blog-api' },
      items: [
        'guides/build-a-blog-api',
        'guides/authentication',
        'guides/deployment',
        'guides/testing',
        'guides/performance',
        'guides/spring-to-jetleaf',
      ],
    },
    {
      type: 'category',
      label: 'Reference',
      link: { type: 'doc', id: 'reference/annotations' },
      items: [
        'reference/annotations',
        'reference/configuration-properties',
        'reference/cli',
        'reference/architecture',
        'reference/glossary',
      ],
    },
    'release-notes',
  ],
};

export default sidebars;
