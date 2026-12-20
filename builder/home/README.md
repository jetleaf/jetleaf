# Jetleaf documentation site

The Docusaurus site for Jetleaf, deployed at https://jetleaf.hapnium.com.

## Develop

```bash
npm install
npm run start
```

The dev server runs on http://localhost:3000.

## Build

```bash
npm run build
```

Static output is written to `build/`.

## Typecheck

```bash
npm run typecheck
```

## Layout

- `docs/` - documentation pages (Markdown/MDX)
- `src/pages/` - standalone pages such as `/platform`, `/packages`, `/guides` and `/community`
- `src/components/` - shared React components
- `src/css/` - design tokens and theme overrides
- `static/` - images and other static assets
- `sidebars.ts` - documentation sidebar
- `docusaurus.config.ts` - site configuration
