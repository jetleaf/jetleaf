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

export default function WhyData() {
  return (
    <MarketingPage
      title="Data access"
      description="Entities, derived queries, transactions, migrations and isolated SQL and document dialects in jetleaf_data."
      eyebrow="Why Jetleaf / Data"
      heading="Persistence without a second runtime."
      lead="jetleaf_data maps annotated Dart classes to tables or documents, derives queries from method names, runs them through a DatabaseClient and coordinates transactions."
    >
      <PageSection title="An entity and a repository">
        <p>
          Entities are plain Dart classes with mutable fields. Repositories
          extend <code>JetleafRepository</code> and declare the queries specific
          to your domain. Inherited methods cover save, find by id, paging,
          deletion and counts.
        </p>
        <CodeWindow code={repositoryCode} filename="lib/user_repository.dart" />
      </PageSection>

      <PageSection title="What the module covers">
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

      <PageSection title="You bring the driver">
        <p>
          Jetleaf defines the persistence engine, not a JDBC-style driver for
          every database. Register a <code>DatabaseDialect</code> and a
          <code>DatabaseClient</code> or <code>ConnectionPool</code> as pods.
          Repository execution and schema synchronization use those.
        </p>
        <NextLinks
          links={[
            { label: 'Data overview', to: '/docs/data/overview' },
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
