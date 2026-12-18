import React from 'react';
import DomainPage from '@site/src/components/DomainPage';

const importCode = `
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

export default function Batch() {
  return (
    <DomainPage
      title="Batch"
      description="Run finite data jobs with Jetleaf CLI runners, transactions, retries and Dart file and database packages."
      heading="Finite jobs with real exit codes."
      lead="Batch work is a CLI application with a beginning and an end. Jetleaf gives it runners, injected services, transactions, retries and scheduling."
      intro={[
        'ApplicationType.NONE starts no server. A CommandLineRunner reads arguments, calls services and returns. ExitCodeGenerator turns failure into a process exit code, and @Scheduled can trigger the same job on a timer. jetleaf_data handles paging and transactions; jetleaf_retry handles transient failures.',
        'For file-driven jobs, use the Dart packages for CSV, Excel, archives and database drivers. Jetleaf does not need to wrap them. They are ordinary libraries inside a pod.',
      ]}
      code={importCode}
      codeFilename="bin/import.dart"
      jetleaf={[
        'A CLI entry point with injected services',
        'CommandLineRunner and process exit codes',
        'Transactions and paging through jetleaf_data',
        'Scheduling and retry around the same job',
        'Versioned migrations before the job runs',
        'A native binary for long-running data work',
      ]}
      packages={[
        { name: 'csv', desc: 'Parser and encoder for CSV files.' },
        { name: 'excel', desc: 'Read, create and update Excel sheets on the server.' },
        { name: 'sqlite3', desc: 'SQLite bindings through dart:ffi, useful for embedded job state.' },
        { name: 'postgres', desc: 'PostgreSQL driver for the source or target database.' },
        { name: 'archive', desc: 'Encoders and decoders for zip, tar, gzip and other archives.' },
        { name: 'cron', desc: 'Cron-style scheduling when the jl scheduler is not the right fit.' },
      ]}
      limits="Jetleaf has no chunk-oriented batch framework with readers, writers and restart metadata like Spring Batch. You compose jobs from runners, repositories and the packages above."
      docs={[
        { label: 'Tooling', to: '/platform/tooling' },
        { label: 'Scheduling', to: '/docs/ecosystem/scheduling' },
        { label: 'Retry', to: '/docs/ecosystem/retry' },
        { label: 'Transactions', to: '/docs/data/transactions' },
      ]}
    />
  );
}
