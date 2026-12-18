import React from 'react';
import Link from '@docusaurus/Link';
import { ArrowRight } from 'lucide-react';
import MarketingPage from '@site/src/components/MarketingPage';
import styles from './styles.module.css';

const stages = [
  { title: 'Filters', detail: 'CORS, CSRF, security' },
  { title: 'Dispatcher', detail: 'route + interceptors' },
  { title: 'Binding', detail: '@PathVariable, @Body' },
  { title: 'Controller', detail: 'returns a value' },
  { title: 'Response', detail: 'JSON, view, bytes' },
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
        <h2 className={styles.sectionHeading}>Every request takes the same path.</h2>
        <p className={styles.sectionText}>
          Filters wrap the request, the dispatcher finds the handler, argument
          resolvers bind it, and the return value handler writes the response.
          Exceptions branch to the resolvers.
        </p>
        <RequestFlow />
        <div className={styles.actions}>
          <Link className={styles.primaryAction} to="/docs/web/overview">
            Web reference <ArrowRight size={15} />
          </Link>
          <Link className={styles.secondaryAction} to="/docs/guides/build-a-blog-api">
            Build a blog API
          </Link>
        </div>
      </div>
    </MarketingPage>
  );
}
