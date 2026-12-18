import React from 'react';
import Link from '@docusaurus/Link';
import useBaseUrl from '@docusaurus/useBaseUrl';
import { ArrowRight } from 'lucide-react';
import MarketingPage from '@site/src/components/MarketingPage';
import styles from './styles.module.css';

const invocationSteps = [
  {
    title: 'Event arrives',
    text: 'The platform passes the payload and environment to the entry point.',
  },
  {
    title: 'Context starts',
    text: 'Jetleaf resolves pods, profiles and configuration for this invocation.',
  },
  {
    title: 'Handler runs',
    text: 'Your service, controller or runner executes with injected dependencies.',
  },
  {
    title: 'Response returns',
    text: 'The value is serialized or written by the adapter.',
  },
  {
    title: 'Context closes',
    text: 'Shutdown hooks flush, dispose and release resources.',
  },
];

const hubNodes = [
  { label: 'Injection', x: 90, y: 50 },
  { label: 'Configuration', x: 280, y: 30 },
  { label: 'Events', x: 470, y: 50 },
  { label: 'Validation', x: 70, y: 170 },
  { label: 'Data', x: 490, y: 170 },
  { label: 'Lifecycle', x: 130, y: 300 },
  { label: 'Security', x: 430, y: 300 },
];

const rules = [
  {
    title: 'Keep the context small',
    text: 'Instantiate only the pods the invocation needs. A function is not the place for a large warm graph.',
  },
  {
    title: 'Close it every time',
    text: 'Run the shutdown sequence so pools, files and clients are released before the process ends.',
  },
  {
    title: 'Do not start schedulers',
    text: 'A function may live for one event. Background loops belong in a long-running worker.',
  },
  {
    title: 'Push state out',
    text: 'Warm instances can be reused, but the platform can also discard them. Keep durable state in a database or queue.',
  },
];

function InvocationTimeline() {
  return (
    <div className={styles.timeline}>
      <div className={styles.timelineSteps}>
        <span className={styles.timelinePulse} aria-hidden="true" />
        {invocationSteps.map((step, index) => (
          <div key={step.title} className={styles.timelineStep}>
            <span
              className={styles.timelineDot}
              style={{ animationDelay: `${index * 0.8}s` }}
            />
            <span className={styles.timelineIndex}>
              {String(index + 1).padStart(2, '0')}
            </span>
            <h3 className={styles.timelineTitle}>{step.title}</h3>
            <p className={styles.timelineText}>{step.text}</p>
          </div>
        ))}
      </div>
      <p className={styles.timelineNote}>
        A warm instance may reuse the process. The lifecycle still assumes it
        will not.
      </p>
    </div>
  );
}

function ContextHub() {
  const logoUrl = useBaseUrl('/img/logo.png');
  const cx = 280;
  const cy = 170;

  return (
    <svg
      className={styles.hub}
      viewBox="0 0 560 340"
      role="img"
      aria-label="A Jetleaf function still has the container: injection, configuration, events, validation, data, lifecycle and security"
    >
      {hubNodes.map((node) => (
        <line
          key={node.label}
          x1={cx}
          y1={cy}
          x2={node.x}
          y2={node.y}
          className={styles.hubLine}
        />
      ))}
      {hubNodes.map((node) => (
        <g key={node.label}>
          <rect
            x={node.x - 65}
            y={node.y - 16}
            width="130"
            height="32"
            className={styles.hubNode}
          />
          <text
            x={node.x}
            y={node.y + 4}
            textAnchor="middle"
            className={styles.hubText}
          >
            {node.label}
          </text>
        </g>
      ))}
      <circle cx={cx} cy={cy} r="62" className={styles.hubRing} />
      <circle cx={cx} cy={cy} r="52" className={styles.hubCore} />
      <image
        href={logoUrl}
        x={cx - 24}
        y={cy - 24}
        width="48"
        height="48"
      />
    </svg>
  );
}

export default function Serverless() {
  return (
    <MarketingPage
      title="Serverless"
      description="Run Jetleaf in a serverless environment: the same container, configuration and lifecycle, for one event at a time."
      heading="One event, one container, no leftovers."
      lead="Serverless does not change how you write Jetleaf. It changes how long the process lives. The platform owns the machine. You own the context."
    >
      <div className={styles.section}>
        <h2 className={styles.sectionHeading}>From event to shutdown</h2>
        <p className={styles.sectionText}>
          A function invocation is a short application run. Jetleaf starts the
          context, handles the event, and closes it.
        </p>
        <InvocationTimeline />
      </div>

      <div className={styles.section}>
        <h2 className={styles.sectionHeading}>A function is still an application</h2>
        <p className={styles.sectionText}>
          The entry point and the lifetime change. The programming model does
          not. Pods, profiles, validation, events, repositories and security
          work the same way inside a function.
        </p>
        <ContextHub />
      </div>

      <div className={styles.darkBand}>
        <h2 className={styles.darkHeading}>
          The platform owns the machine. You own the context.
        </h2>
        <div className={styles.darkGrid}>
          <div>
            <h3 className={styles.darkColumnTitle}>The platform</h3>
            <ul className={styles.darkList}>
              <li>Machines, scaling and networking</li>
              <li>TLS, timeouts and edge retries</li>
              <li>Event transport and cold starts</li>
              <li>Keeping instances warm</li>
            </ul>
          </div>
          <div>
            <h3 className={styles.darkColumnTitle}>Jetleaf</h3>
            <ul className={styles.darkList}>
              <li>Pods, injection and configuration</li>
              <li>Request or event handling</li>
              <li>Validation, events and data access</li>
              <li>Shutdown and resource cleanup</li>
            </ul>
          </div>
        </div>
      </div>

      <div className={styles.section}>
        <h2 className={styles.sectionHeading}>Rules for a function that behaves</h2>
        <div className={styles.rules}>
          {rules.map((rule, index) => (
            <div key={rule.title} className={styles.rule}>
              <span className={styles.ruleNumber}>
                {String(index + 1).padStart(2, '0')}
              </span>
              <div>
                <h3 className={styles.ruleTitle}>{rule.title}</h3>
                <p className={styles.ruleText}>{rule.text}</p>
              </div>
            </div>
          ))}
        </div>
      </div>

      <div className={styles.actions}>
        <Link className={styles.primaryAction} to="/docs/core-concepts/lifecycle">
          Lifecycle reference <ArrowRight size={15} />
        </Link>
        <Link className={styles.secondaryAction} to="/docs/guides/deployment">
          Deployment guide
        </Link>
        <Link className={styles.secondaryAction} to="/cloud">
          Cloud
        </Link>
      </div>
    </MarketingPage>
  );
}
