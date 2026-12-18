import React from 'react';
import DomainPage from '@site/src/components/DomainPage';

const handlerCode = `
@JetleafApplicationStarter()
class HandlerApplication implements CommandLineRunner {
  final EventHandler _handler;

  HandlerApplication(this._handler);

  @override
  Future<void> run(List<String> args) async {
    await _handler.handle(args);
  }
}
`;

export default function Serverless() {
  return (
    <DomainPage
      title="Serverless"
      description="Run Jetleaf in FaaS platforms with the Dart Lambda runtime, Functions Framework or Vercel runtime."
      heading="Functions are just another entry point."
      lead="A serverless function is a short-lived Dart process with an event input. Jetleaf's AOT build, fast startup and ApplicationType.NONE fit that model. The FaaS adapter comes from the platform."
      intro={[
        'Use ApplicationType.NONE and a runner, or a small entry that builds a context, handles one event and exits. Keep the context small, avoid background schedulers, and close the context so the process ends cleanly.',
        'The Dart ecosystem has runtimes and adapters: the AWS Lambda Dart runtime, the Functions Framework for portable functions, the Vercel Dart runtime, and plain Shelf handlers for platforms that accept them. Jetleaf provides the container inside the function, not the deployment platform.',
      ]}
      code={handlerCode}
      codeFilename="bin/handler.dart"
      jetleaf={[
        'Fast AOT startup for cold starts',
        'ApplicationType.NONE for non-server workloads',
        'CLI arguments and runners for event payloads',
        'Configuration from environment variables and profiles',
        'Graceful context close at the end of an invocation',
        'The same container you use locally',
      ]}
      packages={[
        { name: 'aws_lambda_dart_runtime', desc: 'Runtime for AWS Lambda functions in Dart with native AWS event types.' },
        { name: 'functions_framework', desc: 'A portable FaaS framework for Dart functions, with platform adapters.' },
        { name: 'vercel_dart', desc: 'Utilities for serverless functions on the Vercel Dart runtime.' },
        { name: 'shelf', desc: 'The standard Dart HTTP server model, used by several FaaS adapters.' },
      ]}
      limits="Cold starts and the per-request lifecycle belong to the platform. Do not start schedulers or long-lived connection pools inside a function, and do not assume the previous invocation's memory."
      docs={[
        { label: 'Lifecycle', to: '/docs/core-concepts/lifecycle' },
        { label: 'Cloud', to: '/platform/cloud' },
        { label: 'AOT compilation', to: '/docs/core-concepts/aot' },
      ]}
    />
  );
}
