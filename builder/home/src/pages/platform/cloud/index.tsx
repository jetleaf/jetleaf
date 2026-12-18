import React from 'react';
import DomainPage from '@site/src/components/DomainPage';

const cloudConfig = `
server:
  host: 0.0.0.0
  port: 8080

jetleaf:
  profiles:
    active: prod
  data:
    ddl-auto: validate
`;

export default function Cloud() {
  return (
    <DomainPage
      title="Cloud"
      description="Deploy Jetleaf services to cloud platforms with external configuration, profiles, container images and Dart provider SDKs."
      heading="Cloud is a deployment target, not a module."
      lead="Jetleaf services are ordinary executables with external configuration. That is most of what cloud-native needs. The platform supplies the rest."
      intro={[
        'Twelve-factor concerns map directly: configuration from the environment and profiles, stateless processes behind a proxy, logs to stdout, backing services injected as pods, and a self-contained binary. Docker images, Kubernetes manifests and CI stay outside the framework.',
        'Dart packages cover the provider APIs: Google APIs, AWS request signing, Kubernetes, Docker, MinIO/S3, and drivers for Redis, Postgres, MySQL, MongoDB and Firebase Admin. Jetleaf does not need to wrap them. They are pods.',
      ]}
      code={cloudConfig}
      codeLanguage="yaml"
      codeFilename="resources/application-prod.yaml"
      jetleaf={[
        'External configuration and profile-specific files',
        'Environment and command-line overrides',
        'Stateless HTTP services with graceful shutdown',
        'Health and readiness endpoints you control',
        'Native binaries for small container images',
        'The same app locally and in the cluster',
      ]}
      packages={[
        { name: 'googleapis', desc: 'Generated clients for Google Cloud and Workspace APIs.' },
        { name: 'aws_signature_v4', desc: 'AWS Signature Version 4 for signing requests to AWS services.' },
        { name: 'kubernetes', desc: 'Kubernetes client for Dart, including workloads and custom resources.' },
        { name: 'docker', desc: 'Dart wrapper around the Docker CLI for local and CI workflows.' },
        { name: 'minio', desc: 'S3-compatible object storage client for MinIO and AWS S3.' },
        { name: 'redis', desc: 'Redis client for caching, sessions and pub/sub.' },
        { name: 'postgres', desc: 'PostgreSQL driver with pooling and the binary protocol.' },
        { name: 'mongo_dart', desc: 'Pure Dart MongoDB driver with aggregation support.' },
        { name: 'mysql_client', desc: 'Native MySQL and MariaDB client with TLS.' },
        { name: 'firebase_admin', desc: 'Firebase Admin SDK port for auth, messaging and Firestore.' },
      ]}
      limits="There is no Spring Cloud Config, Eureka or Gateway equivalent in Jetleaf. Use the platform (Kubernetes DNS, Consul, etcd) and the packages above."
      docs={[
        { label: 'Deployment guide', to: '/docs/guides/deployment' },
        { label: 'Platform: microservices', to: '/platform/microservices' },
        { label: 'Configuration', to: '/docs/core-concepts/configuration' },
      ]}
    />
  );
}
