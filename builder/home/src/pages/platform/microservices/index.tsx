import React from 'react';
import DomainPage from '@site/src/components/DomainPage';

const restClientCode = `
@Service()
class InventoryGateway {
  final RestClient _rest;

  InventoryGateway(this._rest);

  Future<StockLevel?> stockFor(String sku) async {
    return _rest.get()
        .uri('http://inventory/stock/{sku}', variables: {'sku': sku})
        .execute((response) async => StockLevel.fromJson(await response.json()));
  }
}
`;

export default function Microservices() {
  return (
    <DomainPage
      title="Microservices"
      description="Build independently deployable Dart services with Jetleaf and the Dart gRPC, discovery and messaging packages."
      heading="Small services, one programming model."
      lead="A microservice is still a Jetleaf application: a container, configuration, lifecycle and an optional HTTP server. The boundaries are yours. The runtime is shared."
      intro={[
        'Jetleaf does not ship a service mesh or a discovery server. It gives you a consistent service runtime: ApplicationType.WEB for HTTP services, RestClient for outbound calls, profiles for environments, and the same security and data layers in every service.',
        'The rest of the stack comes from Dart packages. gRPC for typed RPC, Consul or etcd for discovery when the platform does not provide DNS, NATS, Redis or Kafka for messaging, and Docker or Kubernetes for deployment. A Jetleaf service is an ordinary executable, so it fits those tools.',
      ]}
      code={restClientCode}
      codeFilename="lib/inventory_gateway.dart"
      jetleaf={[
        'One container per service, with the same lifecycle and configuration model',
        'RestClient for outbound HTTP calls',
        'Profiles and @ConfigurationProperty for per-service configuration',
        'Security filter chains and method security',
        'Repositories, transactions and migrations',
        'AOT binaries built with jl build',
      ]}
      packages={[
        { name: 'grpc', desc: 'Dart implementation of gRPC for typed service-to-service calls.' },
        { name: 'protobuf', desc: 'Protocol buffers runtime, used with protoc_plugin to generate Dart code.' },
        { name: 'consul', desc: 'Consul API client for service discovery and key-value configuration.' },
        { name: 'etcd', desc: 'Client for etcd, a distributed key-value store often used for discovery and config.' },
        { name: 'nats', desc: 'NATS client for lightweight messaging between services.' },
        { name: 'redis', desc: 'Redis client for caching, pub/sub and shared state.' },
        { name: 'postgres', desc: 'PostgreSQL driver with pooling and the binary protocol.' },
      ]}
      limits="Discovery, load balancing and circuit breaking are not built in. Use the platform or the packages above, and test the failure paths."
      docs={[
        { label: 'Web layer', to: '/platform/web' },
        { label: 'Cloud', to: '/platform/cloud' },
        { label: 'REST client', to: '/docs/web/rest-client' },
      ]}
    />
  );
}
