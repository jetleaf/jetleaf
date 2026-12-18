import React from 'react';
import Head from '@docusaurus/Head';
import Link from '@docusaurus/Link';
import Layout from '@theme/Layout';
import CodeWindow from '@site/src/components/CodeWindow';
import styles from './guide-topic.module.css';

const appCode = `
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_scheduling/jetleaf_scheduling.dart';

@EnableScheduling()
@JetleafApplicationStarter()
class SchedulingApplication {}

void main(List<String> args) async {
  await JetleafApplication.run(SchedulingApplication(), args);
}
`;

const taskCode = `
import 'package:jetleaf/jetleaf.dart';

@Service()
class ScheduledTasks {
  final Log _log = LogFactory.getLog('scheduled-tasks');

  @Scheduled(fixedRate: Duration(seconds: 5))
  void reportCurrentTime() {
    _log.info('The time is now \${DateTime.now().toIso8601String()}');
  }
}
`;

const sections = [
  ['what-you-will-build', 'What you will build'],
  ['what-you-need', 'What you need'],
  ['project', 'Set up the project'],
  ['enable', 'Enable scheduling'],
  ['task', 'Create a scheduled task'],
  ['run', 'Run the application'],
  ['triggers', 'Choose a trigger'],
  ['summary', 'Summary'],
  ['see-also', 'See also'],
];

export default function SchedulingTasks() {
  return (
    <Layout>
      <Head>
        <title>Scheduling tasks · Jetleaf guides</title>
        <meta
          name="description"
          content="Schedule a method to run every five seconds with @EnableScheduling and @Scheduled in Jetleaf."
        />
      </Head>

      <main className={`jl-container ${styles.page}`}>
        <Link to="/guides" className={styles.back}>
          ← All guides
        </Link>

        <header className={styles.header}>
          <div className={styles.tags}>
            <span className={styles.tag}>Scheduling</span>
          </div>
          <h1 className={styles.title}>Scheduling tasks</h1>
          <p className={styles.lead}>
            This guide walks through scheduling a method with Jetleaf. You will
            build an application that prints the current time every five
            seconds.
          </p>
          <div className={styles.meta}>
            <span>About 15 minutes</span>
            <span>Beginner</span>
          </div>
        </header>

        <div className={styles.layout}>
          <article className={styles.content}>
            <h2 id="what-you-will-build">What you will build</h2>
            <p>
              You will build an application that prints the current time every
              five seconds with <code>@Scheduled</code>. It runs as a plain CLI
              application, so no web server is involved.
            </p>

            <h2 id="what-you-need">What you need</h2>
            <ul>
              <li>About 15 minutes</li>
              <li>Dart 3.9 or newer</li>
              <li>An editor with Dart support</li>
            </ul>

            <h2 id="project">Set up the project</h2>
            <p>
              Create a console package and add Jetleaf and the scheduling
              module.
            </p>
            <CodeWindow
              code={`dart create -t console scheduling_tasks
cd scheduling_tasks
dart pub add jetleaf jetleaf_scheduling`}
              language="bash"
              filename="terminal"
            />
            <p>
              Create <code>lib/scheduling_application.dart</code> and{' '}
              <code>bin/main.dart</code> as shown in the next section.
            </p>

            <h2 id="enable">Enable scheduling</h2>
            <p>
              Scheduling is not on by default. Annotate the application class
              with <code>@EnableScheduling()</code>. The scheduler starts with
              the context, in a web service or a CLI app alike.
            </p>
            <CodeWindow code={appCode} filename="bin/main.dart" />

            <h2 id="task">Create a scheduled task</h2>
            <p>
              Add a service with one method annotated with{' '}
              <code>@Scheduled</code>. The method can be synchronous or return a
              <code>Future</code>.
            </p>
            <CodeWindow code={taskCode} filename="lib/scheduled_tasks.dart" />
            <p>
              <code>fixedRate</code> measures the interval between the start of
              one run and the start of the next, regardless of how long the
              method takes.
            </p>
            <div className={styles.note}>
              Exactly one of <code>fixedRate</code>, <code>fixedDelay</code>,{' '}
              <code>cron</code> or <code>type</code> must be set. Add{' '}
              <code>zone</code> when a cron expression should use a specific IANA
              timezone.
            </div>

            <h2 id="run">Run the application</h2>
            <p>
              Run the entry point directly, or start the resident manager first
              for faster reloads.
            </p>
            <CodeWindow
              code={`jl dev
jl run bin/main.dart

# or without the resident manager
dart run bin/main.dart`}
              language="bash"
              filename="terminal"
            />
            <p>The scheduled method runs every five seconds:</p>
            <pre className={styles.output}>
{`[INFO] scheduled-tasks: The time is now 2026-12-18T10:23:01
[INFO] scheduled-tasks: The time is now 2026-12-18T10:23:06
[INFO] scheduled-tasks: The time is now 2026-12-18T10:23:11`}
            </pre>
            <p>
              The application runs until you stop it with Ctrl+C. Shutdown
              follows the normal context lifecycle.
            </p>

            <h2 id="triggers">Choose a trigger</h2>
            <table className={styles.table}>
              <thead>
                <tr>
                  <th>Option</th>
                  <th>Meaning</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td>fixedRate</td>
                  <td>Interval between the start of one run and the start of the next.</td>
                </tr>
                <tr>
                  <td>fixedDelay</td>
                  <td>Interval after the previous run finishes.</td>
                </tr>
                <tr>
                  <td>cron</td>
                  <td>Six-field cron expression: second, minute, hour, day, month, weekday.</td>
                </tr>
                <tr>
                  <td>type</td>
                  <td>A predefined CronType such as hourly or daily.</td>
                </tr>
                <tr>
                  <td>zone</td>
                  <td>IANA timezone used to evaluate the schedule.</td>
                </tr>
              </tbody>
            </table>

            <h2 id="summary">Summary</h2>
            <p>
              You enabled scheduling, wrote a task with a fixed rate, and ran it
              in a Jetleaf CLI application.
            </p>

            <h2 id="see-also">See also</h2>
            <ul>
              <li>
                <Link to="/docs/ecosystem/scheduling">Scheduling reference</Link>
              </li>
              <li>
                <Link to="/docs/core-concepts/lifecycle">Lifecycle</Link>
              </li>
              <li>
                <Link to="/docs/ecosystem/retry">Retry</Link>
              </li>
            </ul>
          </article>

          <aside className={styles.aside}>
            <h2 className={styles.asideTitle}>On this page</h2>
            <ul className={styles.toc}>
              {sections.map(([id, label]) => (
                <li key={id}>
                  <a href={`#${id}`}>{label}</a>
                </li>
              ))}
            </ul>
            <h2 className={styles.asideTitle}>What you need</h2>
            <ul className={styles.needList}>
              <li>Dart 3.9+</li>
              <li>jetleaf</li>
              <li>jetleaf_scheduling</li>
              <li>15 minutes</li>
            </ul>
          </aside>
        </div>

        <footer className={styles.footer}>
          <Link to="/guides" className={styles.next}>
            All guides
          </Link>
          <Link to="/docs/ecosystem/scheduling" className={styles.next}>
            Scheduling reference →
          </Link>
        </footer>
      </main>
    </Layout>
  );
}
