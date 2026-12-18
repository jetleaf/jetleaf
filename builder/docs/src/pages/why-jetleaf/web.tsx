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

export default function WhyWeb() {
  return (
    <MarketingPage
      title="HTTP APIs"
      description="Controllers, routing, request binding, content negotiation, filters and exception advice in jetleaf_web."
      eyebrow="Why Jetleaf / Web"
      heading="HTTP from the first route to the last filter."
      lead="jetleaf_web runs the server, maps annotations to routes, binds request data, negotiates responses and turns exceptions into responses."
    >
      <PageSection title="A controller is a class">
        <p>
          Annotate a class with <code>@RestController</code> and its methods with
          a mapping annotation. Path variables, query parameters, headers,
          cookies, bodies, parts and matrix variables are bound by parameter
          annotation. Returned values are serialized by Jetson or rendered as a
          view.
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
            Path variables, query parameters, headers, cookies, request bodies,
            multipart parts, session attributes and content negotiation.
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
            Outbound calls with URL templates, interceptors, timeouts and
            response extractors.
          </Card>
          <Card title="Views" to="/docs/web/views-and-templates">
            Server-rendered HTML with JTL templates, WebView and Renderable
            values.
          </Card>
          <Card title="Multipart uploads" to="/docs/web/request-handling">
            RequestPart binding with configurable size limits and storage.
          </Card>
          <Card title="Configuration" to="/docs/core-concepts/configuration">
            Server port and host, context path, CORS and CSRF flags, multipart
            limits and profile-specific overrides.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="The order of a request">
        <p>
          Filters run around the whole request. The dispatcher matches a route.
          Interceptors run. Argument resolvers fill the method parameters. The
          controller runs, and a return value handler writes the response. If
          anything throws, exception resolvers find a handler and write an error
          response instead.
        </p>
        <NextLinks
          links={[
            { label: 'Web overview', to: '/docs/web/overview' },
            {
              label: 'Build a blog API',
              to: '/docs/guides/build-a-blog-api',
            },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
