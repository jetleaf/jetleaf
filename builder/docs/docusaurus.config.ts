import type { Config } from '@docusaurus/types';
import type { PluginOptions as SearchOptions } from '@easyops-cn/docusaurus-search-local';

const config: Config = {
  title: 'Jetleaf',
  tagline: 'Enterprise-grade backend framework for Dart, built for pure AOT.',
  favicon: 'img/favicon.png',

  url: 'https://jetleaf.hapnium.com',
  baseUrl: '/',
  trailingSlash: false,

  organizationName: 'jetleaf',
  projectName: 'jetleaf',

  onBrokenLinks: 'throw',
  onBrokenAnchors: 'warn',

  markdown: {
    format: 'detect',
    mermaid: true,
  },

  themes: [
    '@docusaurus/theme-mermaid',
    [
      '@easyops-cn/docusaurus-search-local',
      {
        hashed: true,
        language: ['en'],
        docsRouteBasePath: '/docs',
        indexBlog: false,
        highlightSearchTermsOnTargetPage: true,
        explicitSearchResultPath: true,
        searchResultLimits: 8,
        searchResultContextMaxLength: 60,
      } satisfies SearchOptions,
    ],
  ],

  i18n: {
    defaultLocale: 'en',
    locales: ['en'],
  },

  stylesheets: [
    'https://fonts.googleapis.com/css2?family=Montserrat:wght@500;600;700&family=Open+Sans:wght@400;500;600;700&family=Work+Sans:wght@400;500&family=Source+Code+Pro:wght@400;500;600&display=swap',
  ],

  presets: [
    [
      'classic',
      {
        docs: {
          sidebarPath: './sidebars.ts',
          editUrl: 'https://github.com/jetleaf/jetleaf/tree/main/builder/docs/',
          showLastUpdateTime: false,
          breadcrumbs: true,
        },
        blog: false,
        theme: {
          customCss: './src/css/custom.css',
        },
        sitemap: {
          changefreq: 'weekly',
          priority: 0.7,
        },
      },
    ],
  ],

  themeConfig: {
    image: 'img/logo.png',
    metadata: [
      {
        name: 'keywords',
        content:
          'Jetleaf, Dart, backend framework, dependency injection, IoC, AOT, web framework, Spring Boot, Dart server',
      },
      { name: 'twitter:card', content: 'summary_large_image' },
    ],
    colorMode: {
      defaultMode: 'light',
      disableSwitch: false,
      respectPrefersColorScheme: true,
    },
    announcementBar: {
      id: 'jetleaf-2x',
      content:
        'Jetleaf 2.x is generally available. Read the <a href="/docs/release-notes">release notes</a> for what is new.',
      backgroundColor: '#6cb52d',
      textColor: '#0a0a0a',
      isCloseable: true,
    },
    navbar: {
      title: 'Jetleaf',
      hideOnScroll: false,
      logo: {
        alt: 'Jetleaf logo',
        src: 'img/logo.png',
        srcDark: 'img/logo.png',
        width: 32,
        height: 32,
      },
      items: [
        {
          type: 'docSidebar',
          sidebarId: 'docs',
          position: 'left',
          label: 'Docs',
        },
        {
          to: '/docs/guides/build-a-blog-api',
          label: 'Guides',
          position: 'left',
        },
        {
          to: '/docs/ecosystem',
          label: 'Ecosystem',
          position: 'left',
        },
        {
          to: '/docs/reference/annotations',
          label: 'Reference',
          position: 'left',
        },
        {
          href: 'https://pub.dev/documentation/jetleaf/latest/',
          label: 'API',
          position: 'left',
        },
        {
          href: 'https://github.com/jetleaf/jetleaf',
          label: 'GitHub',
          position: 'right',
          className: 'navbar-github-link',
          'aria-label': 'GitHub repository',
        },
        {
          href: 'https://create.jetleaf.hapnium.com',
          label: 'Project Builder',
          position: 'right',
          className: 'navbar-builder-link',
        },
      ],
    },
    footer: {
      style: 'light',
      links: [
        {
          title: 'Documentation',
          items: [
            { label: 'Introduction', to: '/docs/intro' },
            { label: 'Getting Started', to: '/docs/getting-started/installation' },
            { label: 'Core Concepts', to: '/docs/core-concepts/ioc-container' },
            { label: 'Web', to: '/docs/web/overview' },
            { label: 'Data', to: '/docs/data/overview' },
          ],
        },
        {
          title: 'Ecosystem',
          items: [
            { label: 'Package Overview', to: '/docs/ecosystem' },
            { label: 'Jetson', to: '/docs/ecosystem/jetson' },
            { label: 'JTL Templates', to: '/docs/ecosystem/jtl' },
            { label: 'Security', to: '/docs/ecosystem/security' },
            { label: 'Actuator', to: '/docs/ecosystem/actuator' },
          ],
        },
        {
          title: 'Resources',
          items: [
            { label: 'Guides', to: '/docs/guides/build-a-blog-api' },
            { label: 'Annotation Reference', to: '/docs/reference/annotations' },
            { label: 'Release Notes', to: '/docs/release-notes' },
            { label: 'Project Builder', href: 'https://create.jetleaf.hapnium.com' },
          ],
        },
        {
          title: 'Community',
          items: [
            { label: 'GitHub', href: 'https://github.com/jetleaf/jetleaf' },
            { label: 'Issues', href: 'https://github.com/jetleaf/jetleaf/issues' },
            { label: 'pub.dev', href: 'https://pub.dev/packages/jetleaf' },
            { label: 'Contributing', href: 'https://github.com/jetleaf/jetleaf/blob/main/CONTRIBUTING.md' },
          ],
        },
      ],
      copyright: `Copyright © ${new Date().getFullYear()} Hapnium & Jetleaf Contributors. Built with Docusaurus.`,
    },
    prism: {
      theme: require('prism-react-renderer').themes.github,
      darkTheme: require('prism-react-renderer').themes.vsDark,
      additionalLanguages: ['dart', 'yaml', 'bash', 'json', 'http', 'sql', 'docker', 'properties'],
    },
    mermaid: {
      theme: { light: 'neutral', dark: 'dark' },
    },
  },
};

export default config;
