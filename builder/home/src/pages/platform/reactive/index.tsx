import React from 'react';
import DomainPage from '@site/src/components/DomainPage';

const streamCode = `
@Repository()
class PriceFeed {
  final _prices = PublishSubject<double>();

  Stream<double> get debounced =>
      _prices.debounceTime(const Duration(milliseconds: 250));

  void publish(double price) => _prices.add(price);
}
`;

export default function Reactive() {
  return (
    <DomainPage
      title="Reactive"
      description="What Jetleaf's async model gives you, what reactive streams add, and the Dart packages for operators, SSE and WebSockets."
      heading="Async is not the same as reactive."
      lead="Jetleaf is asynchronous end to end. It is not a reactive-streams framework. Knowing the difference keeps you from expecting backpressure that is not there."
      intro={[
        'Futures and async functions are how Jetleaf runs: pod retrieval returns Future<T>, repository calls and lifecycle hooks are async, and the HTTP server handles requests asynchronously. That is concurrency without blocking the event loop.',
        'Reactive programming adds a stream model with operators and backpressure. Dart has Stream natively, and packages such as rxdart and stream_transform add the operator vocabulary. Use them inside pods and services. Jetleaf\'s web layer is request/response, so for streaming transports pair it with SSE or WebSocket packages.',
      ]}
      code={streamCode}
      codeFilename="lib/price_feed.dart"
      jetleaf={[
        'Async lifecycle hooks and async pod retrieval',
        'Future-returning controller methods',
        'Async repositories and transactions',
        'An application event bus built on async listeners',
        'SSE and WebSocket transports through Dart packages',
        'A server that does not block on synchronous work',
      ]}
      packages={[
        { name: 'rxdart', desc: 'Reactive Extensions for Dart: subjects, operators and combinators.' },
        { name: 'stream_transform', desc: 'Utilities for debouncing, throttling and merging streams.' },
        { name: 'async', desc: 'Core async helpers such as result streams and cancellation.' },
        { name: 'sse', desc: 'Server-Sent Events client and server support.' },
        { name: 'web_socket_channel', desc: 'Cross-platform WebSocket channels for streaming both ways.' },
      ]}
      limits="There is no Reactor or WebFlux equivalent: no built-in reactive HTTP stack and no framework-level backpressure. If you need that end to end, decide whether Stream-based transport over SSE or WebSocket is enough."
      docs={[
        { label: 'Web overview', to: '/docs/web/overview' },
        { label: 'REST client', to: '/docs/web/rest-client' },
        { label: 'Platform: event-driven', to: '/platform/event-driven' },
      ]}
    />
  );
}
