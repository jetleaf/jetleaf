import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  NextLinks,
} from '@site/src/components/MarketingPage';
import styles from './styles.module.css';

const runnerCode = `
@JetleafApplicationStarter()
class ImportApplication implements CommandLineRunner {
  final CustomerImporter _importer;

  ImportApplication(this._importer);

  @override
  Future<void> run(List<String> args) async {
    final rows = const CsvToListConverter().convert(
      await File(args.first).readAsString(),
    );

    for (final row in rows.skip(1)) {
      await _importer.import(row);
    }
  }
}
`;

const stages = ['Trigger', 'Runner', 'Read', 'Process', 'Write', 'Commit', 'Exit'];

const packages = [
  ['csv', 'Parser and encoder for CSV files.'],
  ['excel', 'Read, create and update Excel sheets on the server.'],
  ['sqlite3', 'SQLite bindings through dart:ffi, useful for embedded job state.'],
  ['postgres', 'PostgreSQL driver for the source or target database.'],
  ['archive', 'Encoders and decoders for zip, tar, gzip and other archives.'],
  ['cron', 'Cron-style scheduling when the Jetleaf scheduler is not the right fit.'],
];

function PipelineDiagram() {
  const boxWidth = 110;
  const gap = 15;
  const startX = 20;
  const y = 90;
  const centerX = (index: number) => startX + index * (boxWidth + gap) + boxWidth / 2;

  return (
    <svg
      className={styles.diagram}
      viewBox="0 0 900 250"
      role="img"
      aria-label="A batch job runs from a trigger through a Jetleaf runner, then read, process and write steps, a commit, and an exit code. The read, process and write steps are your code; the runner, commit and exit are Jetleaf."
    >
      {stages.slice(0, -1).map((stage, index) => {
        const x = startX + index * (boxWidth + gap) + boxWidth;
        return (
          <line
            key={stage}
            x1={x}
            y1={y + 30}
            x2={x + gap}
            y2={y + 30}
            className={styles.edge}
          />
        );
      })}

      <path
        d={`M ${centerX(5)} ${y} L ${centerX(5)} 45 L ${centerX(2)} 45 L ${centerX(2)} ${y}`}
        className={styles.loop}
      />
      <text x={centerX(3) + 20} y={38} className={styles.loopLabel}>
        next chunk
      </text>

      {stages.map((stage, index) => (
        <g key={stage}>
          <rect
            x={startX + index * (boxWidth + gap)}
            y={y}
            width={boxWidth}
            height="60"
            className={styles.node}
          />
          <text
            x={centerX(index)}
            y={y + 30}
            textAnchor="middle"
            className={styles.nodeText}
          >
            {stage}
          </text>
          <text
            x={centerX(index)}
            y={y + 46}
            textAnchor="middle"
            className={styles.nodeSub}
          >
            {['schedule', 'CLI app', 'source', 'transform', 'sink', 'checkpoint', 'code'][index]}
          </text>
        </g>
      ))}

      <path
        d={`M ${startX + 2 * (boxWidth + gap)} 190 H ${startX + 5 * (boxWidth + gap) - gap}`}
        className={styles.bracket}
      />
      <text
        x={centerX(3)}
        y={210}
        textAnchor="middle"
        className={styles.bracketLabel}
      >
        your code
      </text>

      <path d={`M ${startX + (boxWidth + gap)} 190 H ${startX + 2 * (boxWidth + gap) - gap}`} className={styles.bracket} />
      <path
        d={`M ${startX + 5 * (boxWidth + gap)} 190 H ${startX + 7 * (boxWidth + gap) - gap}`}
        className={styles.bracket}
      />
      <text x={centerX(1)} y={210} textAnchor="middle" className={styles.bracketLabel}>
        Jetleaf
      </text>
      <text x={centerX(5) + 55} y={210} textAnchor="middle" className={styles.bracketLabel}>
        Jetleaf
      </text>
    </svg>
  );
}

export default function Batch() {
  return (
    <MarketingPage
      title="Batch"
      description="Batch processing with Jetleaf: finite data jobs, CLI runners, transactions, retries, scheduling and Dart file and database packages."
      heading="Finite data, handled once."
      lead="Batch processing is a finite amount of data processed without a person in the middle. Jetleaf gives the job a container, a runner, transactions, retries, scheduling and exit codes. You bring the reader and writer."
    >
      <div className={styles.section}>
        <h2 className={styles.sectionHeading}>What batch processing is</h2>
        <div className={styles.statements}>
          <div className={styles.statement}>
            <span className={styles.statementWord}>Finite</span>
            <p>It starts, processes a bounded set of data, and ends.</p>
          </div>
          <div className={styles.statement}>
            <span className={styles.statementWord}>Unattended</span>
            <p>It does not wait for a user. It runs from a schedule, a queue or a command.</p>
          </div>
          <div className={styles.statement}>
            <span className={styles.statementWord}>Repeatable</span>
            <p>It can be rerun, retried and reasoned about. Exit codes tell the platform what happened.</p>
          </div>
        </div>
      </div>

      <div className={styles.band}>
        <h2 className={styles.bandHeading}>A job is a pipeline.</h2>
        <p className={styles.bandText}>
          Most batch jobs read, transform, write and checkpoint. Jetleaf
          supplies the application around that loop. The read, process and write
          steps are yours.
        </p>
        <PipelineDiagram />
      </div>

      <div className={styles.section}>
        <h2 className={styles.sectionHeading}>What Jetleaf provides</h2>
        <ul className={styles.provides}>
          <li>An entry point and ApplicationType detection</li>
          <li>CommandLineRunner and ApplicationRunner</li>
          <li>Exit codes through ExitCodeGenerator</li>
          <li>@Scheduled jobs and cron triggers</li>
          <li>@Retryable with backoff and recovery</li>
          <li>@Transactional boundaries and repositories</li>
          <li>Versioned migrations before the job runs</li>
          <li>Actuator performance and memory monitoring</li>
        </ul>
      </div>

      <div className={styles.split}>
        <div>
          <h2 className={styles.sectionHeading}>A runner is the job</h2>
          <p className={styles.sectionText}>
            The entry point is a normal Jetleaf application. Dependencies are
            injected, arguments arrive as a list, and the process exits with a
            code the platform can read. A file, a database, a queue or an API
            can be the source.
          </p>
        </div>
        <CodeWindow code={runnerCode} filename="bin/import.dart" />
      </div>

      <div className={styles.cloudSection}>
        <h2 className={styles.sectionHeading}>Batch in the cloud</h2>
        <p className={styles.sectionText}>
          A batch job is a container that exits. The platform schedules it,
          scales it and reads its exit code. Nothing about the job needs a
          long-running server.
        </p>
        <div className={styles.cloudFlow}>
          <span className={styles.cloudStep}>Scheduler or queue</span>
          <span className={styles.cloudArrow}>→</span>
          <span className={styles.cloudStep}>Jetleaf container</span>
          <span className={styles.cloudArrow}>→</span>
          <span className={styles.cloudStep}>Exit code</span>
        </div>
      </div>

      <div className={styles.packageSection}>
        <h2 className={styles.sectionHeading}>Integration with common technologies</h2>
        <p className={styles.sectionText}>
          Files, spreadsheets, archives and databases all have Dart packages.
          Register them as pods and use them from the job.
        </p>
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
      </div>

      <div className={styles.limitSection}>
        <h2 className={styles.limitHeading}>What is not here</h2>
        <p className={styles.limitText}>
          Jetleaf is not Spring Batch. There is no chunk engine with
          ItemReader/ItemWriter, no job repository with restart metadata, no
          step scopes and no partitioning out of the box. If a job needs those,
          build them on runners, repositories and transactions, or use a
          dedicated Dart batch library.
        </p>
        <NextLinks
          links={[
            { label: 'Scheduling', to: '/docs/ecosystem/scheduling' },
            { label: 'Retry', to: '/docs/ecosystem/retry' },
            { label: 'Transactions', to: '/docs/data/transactions' },
            { label: 'Deployment', to: '/docs/guides/deployment' },
          ]}
        />
      </div>
    </MarketingPage>
  );
}
