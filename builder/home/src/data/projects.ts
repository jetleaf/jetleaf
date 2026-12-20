export type StarterProject = {
  name: string;
  title: string;
  category: string;
  desc: string;
  packages: string[];
};

export function titleize(name: string): string {
  return name
    .replace(/[_-]/g, ' ')
    .replace(/\b\w/g, (character) => character.toUpperCase());
}

/**
 * Curated metadata for the starter projects. The live directory list comes
 * from GitHub; projects that appear there without an entry are described
 * from their README.
 */
export const projectCatalog: StarterProject[] = [
  {
    name: 'ecommerce_catalog_api',
    title: 'Ecommerce catalog API',
    category: 'APIs',
    desc: 'Product catalog, cart and order placement as a REST service, with multi-field validation and problem-detail errors.',
    packages: ['jetleaf_web', 'jetleaf_validation'],
  },
  {
    name: 'event_driven_order_hub',
    title: 'Event-driven order hub',
    category: 'Event-driven',
    desc: 'A checkout pipeline where domain events decouple notifications, inventory and analytics from the order logic.',
    packages: ['jetleaf_web'],
  },
  {
    name: 'server_rendered_portal',
    title: 'Server-rendered portal',
    category: 'Full-stack',
    desc: 'A developer portal rendered with JTL: layouts, partials, loops, conditionals, forms and server-side validation.',
    packages: ['jetleaf_web', 'jtl'],
  },
  {
    name: 'resilient_webhook_forwarder',
    title: 'Resilient webhook forwarder',
    category: 'Event-driven',
    desc: 'A webhook dispatcher with retryable delivery, exponential backoff, a recovery path and a dead-letter log.',
    packages: ['jetleaf_web', 'jetleaf_retry'],
  },
  {
    name: 'actuator_cloud_microservice',
    title: 'Actuator cloud microservice',
    category: 'Platform',
    desc: 'A containerized service with health, metrics and info endpoints, Kubernetes probes and graceful shutdown.',
    packages: ['jetleaf_web', 'jetleaf_actuator'],
  },
  {
    name: 'multienv_saas_config',
    title: 'Multi-environment SaaS config',
    category: 'Platform',
    desc: 'Cascading profile files, typed configuration binding and profile-conditional pods for a multi-tenant service.',
    packages: ['jetleaf_web'],
  },
  {
    name: 'advanced_ioc_lifecycle',
    title: 'Advanced IoC lifecycle',
    category: 'Platform',
    desc: 'Scopes, lazy initialization, primary and qualified candidates, ordering and lifecycle callbacks in one app.',
    packages: ['jetleaf_web'],
  },
  {
    name: 'high_throughput_telemetry',
    title: 'High-throughput telemetry',
    category: 'APIs',
    desc: 'High-frequency ingestion with fast JSON parsing, chunked streaming responses and runtime memory tracking.',
    packages: ['jetleaf_web', 'jetson', 'jetleaf_actuator'],
  },
  {
    name: 'batch_etl_cron_cli',
    title: 'Batch ETL cron CLI',
    category: 'Batch & CLI',
    desc: 'A headless ETL importer with a command-line entry point, data validation and recurring cron tasks.',
    packages: ['jetleaf_scheduling'],
  },
  {
    name: 'fullstack_flutter_sync',
    title: 'Fullstack Flutter sync',
    category: 'Full-stack',
    desc: 'A Flutter client and a Jetleaf API sharing models and contracts through a common Dart package.',
    packages: ['jetleaf_web', 'jetleaf_validation'],
  },
  {
    name: 'social_media',
    title: 'Social media',
    category: 'Full-stack',
    desc: 'A full social platform: timelines, events, scheduled maintenance, SSR, uploads, rate limiting, security filters and monitoring.',
    packages: ['jetleaf_web', 'jetleaf_scheduling', 'jetleaf_actuator', 'jtl'],
  },
  {
    name: 'microservices',
    title: 'Microservices',
    category: 'Microservices',
    desc: 'A gateway and four standalone services in one Dart workspace, with retries and shared serialization.',
    packages: ['jetleaf_web', 'jetleaf_retry', 'jetson'],
  },
];

export const catalogOrder = new Map(
  projectCatalog.map((project, index) => [project.name, index]),
);
