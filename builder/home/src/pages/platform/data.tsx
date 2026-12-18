import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

const repositoryCode = `
@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'email_address', nullable: false, unique: true)
  String email = '';

  @CreatedDate()
  DateTime? createdAt;
}

@Repository()
class UserRepository extends JetleafRepository<User, String> {
  Future<User?> findByEmail(String email) async => query();

  Future<List<User>> findByNameContaining(String name) async => queryList();
}
`;

export default function PlatformData() {
  return (
    <MarketingPage
      title="Data"
      description="How jetleaf_data maps entities, derives queries, runs transactions and manages schema without runtime reflection."
      eyebrow="Platform / Data"
      heading="Persistence without a second runtime."
      lead="jetleaf_data maps annotated Dart classes to tables or documents, derives queries from method names, runs them through a DatabaseClient and coordinates transactions. It is a Jetleaf persistence engine, not Hibernate."
    >
      <PageSection title="The shape of the layer">
        <p>
          A repository is a proxy around your methods. The repository context
          resolves an executor, a <code>DatabaseClient</code> and a
          <code>DatabaseDialect</code>, derives the query from the method name
          or annotation, and binds parameters. <code>@Transactional</code> opens
          and closes the transaction around the call through a
          <code>PlatformTransactionManager</code>.
        </p>
        <CodeWindow code={repositoryCode} filename="lib/user_repository.dart" />
      </PageSection>

      <PageSection title="What you get">
        <CardGrid>
          <Card title="Entities and mapping" to="/docs/data/entities">
            Table and column mapping, generated values, relationships,
            indexes, auditing fields and optimistic locking.
          </Card>
          <Card title="Repositories" to="/docs/data/repositories">
            The repository hierarchy, custom repositories, paging and sorting.
          </Card>
          <Card title="Queries" to="/docs/data/queries">
            Derived query methods, JQL, native Query, Modifying and Param.
          </Card>
          <Card title="Transactions" to="/docs/data/transactions">
            Transactional boundaries, propagation, isolation, timeouts and
            rollback rules.
          </Card>
          <Card title="Migrations" to="/docs/data/migrations">
            Versioned migrations, checksum validation, schema generation and
            ddl-auto modes.
          </Card>
          <Card title="Dialects" to="/docs/data/dialects">
            PostgreSQL, MySQL, SQLite and MongoDB dialects, with strict library
            isolation.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="What you bring">
        <p>
          Jetleaf defines the persistence engine, not a JDBC-style driver for
          every database. Register a <code>DatabaseDialect</code> and a
          <code>DatabaseClient</code> or <code>ConnectionPool</code> as pods.
          Repository execution and schema synchronization use them. Without a
          client, a repository has nothing to talk to.
        </p>
        <p>
          Dialects are isolated by import. An app using MongoDB imports
          <code>package:jetleaf_data/mongo.dart</code> and never sees
          PostgreSQL symbols.
        </p>
      </PageSection>

      <PageSection title="Schema modes">
        <p>
          <code>jetleaf.data.ddl-auto</code> controls automatic DDL. The
          effective default is <code>update</code> when a client and dialect are
          available, so set it explicitly.
        </p>
        <table>
          <thead>
            <tr>
              <th>Mode</th>
              <th>Behavior</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>none</td>
              <td>No automatic DDL.</td>
            </tr>
            <tr>
              <td>validate</td>
              <td>Checks that tables and columns exist. Throws on mismatch.</td>
            </tr>
            <tr>
              <td>update</td>
              <td>Creates missing tables and indexes, adds new columns.</td>
            </tr>
            <tr>
              <td>create</td>
              <td>Drops and recreates entity tables on startup.</td>
            </tr>
            <tr>
              <td>create-drop</td>
              <td>Creates on startup and drops on shutdown.</td>
            </tr>
          </tbody>
        </table>
        <p>
          Use <code>validate</code> or <code>none</code> in production and apply
          versioned migrations instead.
        </p>
      </PageSection>

      <PageSection title="Migrating from JPA and Hibernate">
        <ul>
          <li>
            The annotations are Jetleaf's, not JPA's. Expect to rewrite
            mappings: <code>@Entity</code>, <code>@Table</code>,
            <code>@Column</code>, <code>@Id</code> and
            <code>@GeneratedValue(strategy: ...)</code>.
          </li>
          <li>
            <code>@Version</code> is <code>@DataVersion</code> here.
          </li>
          <li>
            There is no Hibernate underneath. Behavior around flushing, lazy
            loading and dirty checking will not match exactly. Write
            integration tests against the real database.
          </li>
          <li>
            JPQL is not supported. Use derived queries, JQL or native
            <code>@Query</code>.
          </li>
          <li>
            You must supply the database client and dialect. Check that your
            database has a dialect before planning the migration.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Trade-offs">
        <ul>
          <li>
            Four dialects ship today. Exotic databases mean writing a dialect
            and a client.
          </li>
          <li>
            You own connection pooling, credentials and driver upgrades.
          </li>
          <li>
            Automatic DDL is convenient in development and dangerous in
            production. Use migrations.
          </li>
        </ul>
        <NextLinks
          links={[
            { label: 'Data overview', to: '/docs/data/overview' },
            { label: 'Build a blog API', to: '/docs/guides/build-a-blog-api' },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
