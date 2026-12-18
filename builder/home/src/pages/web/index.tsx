import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  NextLinks,
} from '@site/src/components/MarketingPage';
import styles from './styles.module.css';

const controllerCode = `
@RestController('/api/articles')
class ArticleController {
  final ArticleService _articles;

  ArticleController(this._articles);

  @GetMapping(path: '/{id}')
  Future<Article> get(@PathVariable(value: 'id') String id) {
    return _articles.findById(id);
  }

  @PostMapping(path: '/')
  Future<ResponseBody<Article>> create(
    @RequestBody() @Validated() CreateArticle draft,
  ) async {
    final article = await _articles.create(draft);
    return ResponseBody.of(HttpStatus.CREATED, article);
  }
}
`;

const adviceCode = `
@RestControllerAdvice()
class ApiExceptionHandler {
  @ExceptionHandler([ClassType<NotFoundException>()])
  ResponseBody<Map<String, Object?>> notFound(NotFoundException ex) =>
      ResponseBody.of(HttpStatus.NOT_FOUND, {
        'error': 'not_found',
        'message': ex.message,
      });
}
`;

const stages = [
  { title: 'Filters', detail: 'CORS, CSRF, security' },
  { title: 'Dispatcher', detail: 'route + interceptors' },
  { title: 'Binding', detail: '@PathVariable, @Body' },
  { title: 'Controller', detail: 'returns a value' },
  { title: 'Response', detail: 'JSON, view, bytes' },
];

const capabilities = [
  ['Routing', 'Class base paths, method mappings, path patterns, context paths and programmatic routes.'],
  ['Request binding', 'Path, query, header, cookie, body, part, matrix, session and request attributes.'],
  ['Responses', 'Plain values, ResponseBody, status codes, headers, redirects and raw bytes.'],
  ['Middleware', 'Filters, once-per-request filters, interceptors, CORS and CSRF.'],
  ['Error handling', 'RestControllerAdvice, ExceptionHandler and resolver ordering.'],
  ['Views', 'JTL templates, WebView and Renderable values for server-rendered HTML.'],
  ['REST client', 'URL templates, interceptors, timeouts and response extractors for outbound calls.'],
  ['Multipart', 'RequestPart binding with configurable size limits and storage.'],
];

const packages = [
  ['shelf', 'Minimal HTTP server model, useful for mounting Shelf handlers or middleware.'],
  ['shelf_router', 'Request router for code that already lives in the Shelf ecosystem.'],
  ['dio', 'Feature-rich HTTP client with interceptors, form data, cancellation and timeouts.'],
  ['http', 'Composable, multi-platform, Future-based HTTP client.'],
  ['web_socket_channel', 'Cross-platform WebSocket channels for bidirectional streaming.'],
  ['shelf_web_socket', 'Shelf handler that wires up a listener for every WebSocket connection.'],
  ['sse', 'Client and server support for Server-Sent Events with corresponding POST requests.'],
];

function RequestFlow() {
  return (
    <svg
      className={styles.diagram}
      viewBox="0 0 900 280"
      role="img"
      aria-label="A request passes through filters, the dispatcher, argument binding and the controller, then a return value handler writes the response. Exceptions go to exception resolvers."
    >
      <defs>
        <marker
          id="web-arrow"
          viewBox="0 0 6 6"
          refX="5"
          refY="3"
          markerWidth="6"
          markerHeight="6"
          orient="auto-start-reverse"
        >
          <path d="M0,0 L6,3 L0,6 z" className={styles.arrowHead} />
        </marker>
        <marker
          id="web-error-arrow"
          viewBox="0 0 6 6"
          refX="5"
          refY="3"
          markerWidth="6"
          markerHeight="6"
          orient="auto-start-reverse"
        >
          <path d="M0,0 L6,3 L0,6 z" className={styles.errorArrowHead} />
        </marker>
      </defs>

      {stages.slice(0, -1).map((stage, index) => {
        const x = 10 + index * 180 + 150;
        return (
          <line
            key={stage.title}
            x1={x}
            y1="82"
            x2={x + 30}
            y2="82"
            className={styles.edge}
            markerEnd="url(#web-arrow)"
          />
        );
      })}

      {stages.map((stage, index) => {
        const x = 10 + index * 180;
        return (
          <g key={stage.title}>
            <rect x={x} y="50" width="150" height="64" className={styles.node} />
            <text x={x + 75} y="78" textAnchor="middle" className={styles.nodeTitle}>
              {stage.title}
            </text>
            <text x={x + 75} y="96" textAnchor="middle" className={styles.nodeDetail}>
              {stage.detail}
            </text>
          </g>
        );
      })}

      <line
        x1="625"
        y1="114"
        x2="625"
        y2="190"
        className={styles.errorEdge}
        markerEnd="url(#web-error-arrow)"
      />
      <text x="635" y="156" className={styles.edgeLabel}>
        throws
      </text>
      <rect x="500" y="190" width="250" height="55" className={styles.errorNode} />
      <text x="625" y="213" textAnchor="middle" className={styles.nodeTitle}>
        Exception resolvers
      </text>
      <text x="625" y="231" textAnchor="middle" className={styles.nodeDetail}>
        @ExceptionHandler, built-ins
      </text>
    </svg>
  );
}

export default function Web() {
  return (
    <MarketingPage
      title="Web"
      description="Controllers, routing, request binding, responses, middleware, error handling, views and the REST client in jetleaf_web."
      heading="HTTP from the first route to the last filter."
      lead="The web layer is an optional package, not the framework itself. A CLI app never imports it. When you build an HTTP service, jetleaf_web provides routing, binding, serialization, filters, error mapping, uploads and an outbound client on the same container."
    >
      <div className={styles.diagramSection}>
        <RequestFlow />
      </div>

      <div className={styles.split}>
        <div>
          <h2 className={styles.sectionHeading}>A controller is a class</h2>
          <p className={styles.sectionText}>
            Annotate a class with <code>@RestController</code> and its methods
            with a mapping annotation. Parameters are bound by annotation, not
            by position. Returned values are serialized by Jetson, rendered as a
            view, or written through a return value handler.
          </p>
        </div>
        <CodeWindow code={controllerCode} filename="lib/article_controller.dart" />
      </div>

      <div className={styles.split}>
        <CodeWindow code={adviceCode} filename="lib/api_exception_handler.dart" />
        <div>
          <h2 className={styles.sectionHeading}>Errors are advice</h2>
          <p className={styles.sectionText}>
            A <code>@RestControllerAdvice</code> class maps exceptions to
            responses in one place. <code>@ExceptionHandler</code> takes the
            exception types it handles, and the resolver chain falls back to the
            built-in handlers when nothing matches.
          </p>
        </div>
      </div>

      <div className={styles.capSection}>
        <h2 className={styles.sectionHeading}>What the layer covers</h2>
        <p className={styles.sectionText}>
          Everything below ships in <code>jetleaf_web</code>. Add the package
          only when the application serves HTTP.
        </p>
        <div className={styles.capGrid}>
          {capabilities.map(([title, text]) => (
            <div key={title} className={styles.capItem}>
              <h3 className={styles.capTitle}>{title}</h3>
              <p className={styles.capText}>{text}</p>
            </div>
          ))}
        </div>
      </div>

      <div className={styles.packageSection}>
        <h2 className={styles.sectionHeading}>Packages next to Jetleaf</h2>
        <div className={styles.packageList}>
          {packages.map(([name, desc]) => (
            <a
              key={name}
              href={`https://pub.dev/packages/${name}`}
              className={styles.packageItem}
            >
              <span className={styles.packageName}>{name}</span>
              <span className={styles.packageDesc}>{desc}</span>
              <span className={styles.packageArrow} aria-hidden="true">
                ↗
              </span>
            </a>
          ))}
        </div>
        <p className={styles.limit}>
          The web layer is request/response. For streaming transports, pair it
          with the SSE or WebSocket packages above.
        </p>
      </div>

      <div className={styles.lastSection}>
        <NextLinks
          links={[
            { label: 'Web overview', to: '/docs/web/overview' },
            { label: 'Controllers', to: '/docs/web/controllers' },
            { label: 'Build a blog API', to: '/docs/guides/build-a-blog-api' },
          ]}
        />
      </div>
    </MarketingPage>
  );
}
