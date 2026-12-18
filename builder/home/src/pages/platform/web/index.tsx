import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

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

export default function PlatformWeb() {
  return (
    <MarketingPage
      title="Web"
      description="Controllers, routing, request binding, content negotiation, filters, exception advice and the REST client in jetleaf_web."
      eyebrow="Platform / Web"
      heading="HTTP from the first route to the last filter."
      lead="The web layer is an optional package, not the framework itself. A CLI app never imports it. When you do build an HTTP service, jetleaf_web provides routing, argument binding, serialization, content negotiation, filters, error mapping, uploads and a client for outbound calls on the same container."
    >
      <PageSection title="A controller is a class">
        <p>
          Annotate a class with <code>@RestController</code> and its methods with
          a mapping annotation. Parameters are bound by annotation, not by
          position or naming convention. Returned values are serialized by
          Jetson, rendered as a view, or written through a return value handler.
        </p>
        <CodeWindow code={controllerCode} filename="lib/article_controller.dart" />
      </PageSection>

      <PageSection title="What the module covers">
        <CardGrid>
          <Card title="Routing" to="/docs/web/controllers">
            Class-level base paths, method mappings, path patterns, context
            paths and programmatic routes.
          </Card>
          <Card title="Request binding" to="/docs/web/request-handling">
            Path variables, query parameters, headers, cookies, bodies,
            multipart parts, matrix variables, session and request attributes.
          </Card>
          <Card title="Responses" to="/docs/web/responses">
            Plain values, ResponseBody, status codes, headers, redirects and raw
            bytes.
          </Card>
          <Card title="Middleware" to="/docs/web/middleware">
            Filters, once-per-request filters, interceptors, CORS and CSRF.
          </Card>
          <Card title="Error handling" to="/docs/web/error-handling">
            RestControllerAdvice, ExceptionHandler and resolver ordering.
          </Card>
          <Card title="REST client" to="/docs/web/rest-client">
            URL templates, interceptors, timeouts and response extractors for
            outbound calls.
          </Card>
          <Card title="Views" to="/docs/web/views-and-templates">
            Server-rendered HTML with JTL, WebView and Renderable values.
          </Card>
          <Card title="Multipart" to="/docs/web/request-handling">
            RequestPart binding with configurable size limits and storage.
          </Card>
          <Card title="Configuration" to="/docs/core-concepts/configuration">
            Port, host, context path, CORS and CSRF flags, upload limits and
            profile overrides.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="How a request is handled">
        <ol>
          <li>
            Filters run around the whole request. CORS, CSRF and the security
            filter chain live here when those modules are present.
          </li>
          <li>The dispatcher matches the method and path to a handler.</li>
          <li>Interceptors run before the handler.</li>
          <li>Argument resolvers fill the method parameters.</li>
          <li>The controller method runs and returns a value.</li>
          <li>
            A return value handler writes the response, choosing a
            representation through content negotiation.
          </li>
          <li>
            If anything throws, exception resolvers find a matching handler and
            write an error response.
          </li>
        </ol>
      </PageSection>

      <PageSection title="Defaults you should know">
        <table>
          <thead>
            <tr>
              <th>Setting</th>
              <th>Default</th>
              <th>Notes</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>server.port</td>
              <td>8080</td>
              <td>Override per environment.</td>
            </tr>
            <tr>
              <td>server.host</td>
              <td>localhost</td>
              <td>Use 0.0.0.0 inside a container.</td>
            </tr>
            <tr>
              <td>server.context-path</td>
              <td>/</td>
              <td>Applied once to every route.</td>
            </tr>
            <tr>
              <td>jetleaf.web.cors.enabled</td>
              <td>false</td>
              <td>Enable explicitly for browser clients.</td>
            </tr>
            <tr>
              <td>jetleaf.web.csrf.enabled</td>
              <td>false</td>
              <td>Enable for cookie-based sessions.</td>
            </tr>
            <tr>
              <td>Multipart limits</td>
              <td>50 MB total, 10 MB per file</td>
              <td>Configurable through jetleaf.web.multipart.</td>
            </tr>
          </tbody>
        </table>
      </PageSection>

      <PageSection title="Where it differs from Spring MVC">
        <ul>
          <li>
            There is no <code>@ResponseBody</code>. <code>@RestController</code>
            serializes return values. <code>@Controller</code> is for
            view-returning handlers.
          </li>
          <li>
            Views use <code>@WebView(route, ignoreContextPath, method)</code>,
            <code>Renderable</code> and <code>RenderableWebView</code> rather
            than a view resolver per template engine.
          </li>
          <li>
            Programmatic routes use <code>RouterBuilder</code> and
            <code>RouterRegistry</code>, not a <code>Router</code> pod.
          </li>
          <li>
            <code>@ExceptionHandler</code> takes explicit types, for example
            <code>@ExceptionHandler([ClassType&lt;NotFoundException&gt;()])</code>.
          </li>
          <li>
            Parameter annotations name their source, for example
            <code>@PathVariable(value: 'id')</code>.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Packages to reach for">
        <p>
          Jetleaf owns routing, binding, negotiation and filters. These cover
          adjacent needs without replacing the web layer.
        </p>
        <CardGrid columns={2}>
          <Card title="shelf" href="https://pub.dev/packages/shelf">
            A minimal HTTP server model for Dart, useful when you need to mount
            an existing Shelf handler or middleware.
          </Card>
          <Card title="shelf_router" href="https://pub.dev/packages/shelf_router">
            A request router for Shelf, for code that already lives in that
            ecosystem.
          </Card>
          <Card title="dio" href="https://pub.dev/packages/dio">
            A feature-rich HTTP client with interceptors, form data,
            cancellation and timeouts.
          </Card>
          <Card title="http" href="https://pub.dev/packages/http">
            A composable, multi-platform, Future-based API for HTTP requests.
          </Card>
          <Card title="web_socket_channel" href="https://pub.dev/packages/web_socket_channel">
            Cross-platform WebSocket channels for bidirectional streaming.
          </Card>
          <Card title="shelf_web_socket" href="https://pub.dev/packages/shelf_web_socket">
            A Shelf handler that wires up a listener for every WebSocket
            connection.
          </Card>
          <Card title="sse" href="https://pub.dev/packages/sse">
            Client and server support for Server-Sent Events with corresponding
            POST requests.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="Trade-offs">
        <ul>
          <li>
            The web layer is request and response. For streaming or reactive
            workloads, look elsewhere.
          </li>
          <li>
            JSON, XML and YAML go through Jetson converters. Custom media types
            need a converter.
          </li>
          <li>
            jetleaf_actuator has no HTTP endpoints. Health checks are your own
            controller.
          </li>
        </ul>
        <NextLinks
          links={[
            { label: 'Web overview', to: '/docs/web/overview' },
            { label: 'Build a blog API', to: '/docs/guides/build-a-blog-api' },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
