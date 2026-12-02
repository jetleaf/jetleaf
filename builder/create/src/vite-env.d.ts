/**
 * Ambient typings for assets and environment variables.
 *
 * These are declared locally (instead of relying on `vite/client`) so editors
 * and tsc resolve CSS-module imports under any tsconfig.
 */
declare module '*.module.css' {
  const moduleClasses: { readonly [key: string]: string };
  export default moduleClasses;
}

declare module '*.css';

/**
 * Defines the shape of environment variables exposed via `import.meta.env`.
 *
 * Add any custom VITE_ variables here to get proper TypeScript typings.
 */
interface ImportMetaEnv {
  /** Base API URL for the application, injected via Vite. */
  readonly VITE_BASE_API_URL: string
}

/**
 * Extends the `ImportMeta` interface with typed `env` access.
 */
interface ImportMeta {
  /** Typed access to environment variables. */
  readonly env: ImportMetaEnv
}