import 'package:data_proxy_app/_jetleaf/test.dart';
import 'package:data_proxy_app/account_repository.dart';
import 'package:data_proxy_app/data_config.dart';
import 'package:data_proxy_app/data_proxy_application.dart';
import 'package:data_proxy_app/dev_repository.dart';
import 'package:data_proxy_app/primary_repository.dart';
import 'package:data_proxy_app/user.dart';
import 'package:data_proxy_app/user_repository.dart';
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart' show EmptyResultDataAccessException;
import 'package:jetleaf_data/paging.dart';
import 'package:test/test.dart';

void main() {
  test(
    'generated repositories are injected and execute every supported query form',
    () async {
      final context = await JetleafApplication.run(
        DataProxyApplication(),
        const ['--jetleaf.application.type=none'],
        aotRegistrar: registerTestGeneratedArtifacts,
      );
      expect(context, isNotNull, reason: 'application context did not start');

      try {
        final users = await context!.get(Class<UserRepository>());
        final accounts = await context.get(Class<AccountRepository>());
        final config = await context.get(Class<DataConfig>());

        // Derived single results.
        final user = await users.findByEmail('ada@example.com');
        expect(user, isNotNull);
        expect(user!.email, 'ada@example.com');
        expect(await users.findByEmailIgnoreCase('ADA@EXAMPLE.COM'), isNotNull);

        // Collections, ordering, comparisons, In, Top and Iterable.
        expect(await users.findByActiveTrueOrderByNameAsc(), hasLength(1));
        expect(await users.findByAgeGreaterThanEqual(30), hasLength(1));
        expect(await users.findByAddressCity('London'), hasLength(1));
        expect(
          config.client.statements.any(
            (sql) => sql.toUpperCase().contains('JOIN'),
          ),
          isTrue,
          reason: 'nested paths must join the relationship table',
        );

        // DTO projections: the generated method maps the entity to the DTO.
        final summary = await users.getByAge(36);
        expect(summary.email, 'ada@example.com');
        expect(summary.name, 'Ada');
        final summaries = await users.findByAgeLessThan(40);
        expect(summaries.single.email, 'ada@example.com');

        // Interface projection: a generated wrapper forwards the getters.
        final view = await users.getById(36);
        expect(view.email, 'ada@example.com');
        expect(view.name, 'Ada');
        final viewPage = await users.findByAgeIsNotNull(PageRequest(0, 10));
        expect(viewPage.getTotalElements(), 1);
        expect(viewPage.getContent().single.email, 'ada@example.com');
        final slice =
            await users.findByAgeGreaterThan(30, PageRequest(0, 10));
        expect(slice.getContent(), hasLength(1));
        expect(await users.findByEmailIn({'ada@example.com'}), hasLength(1));
        expect(await users.findTopByOrderByIdDesc(), isNotNull);
        expect(await users.findByEmailIsNotNull(), hasLength(1));

        // Required single result.
        expect(await users.getByEmail('ada@example.com'), isA<User>());

        // Count, exists and derived delete.
        expect(await users.countByActiveTrue(), 1);
        expect(await users.existsByEmail('ada@example.com'), isTrue);
        expect(await users.findByNameIsNotNull().toList(), hasLength(1));
        expect(await users.deleteByEmail('ada@example.com'), 1);

        // Inherited CRUD, paging and save.
        expect(await users.findById(1), isNotNull);
        expect(await users.findAll(), hasLength(1));
        final created = User()..email = 'new@example.com';
        expect(await users.save(created), same(created));
        final userPage = await users.findPage(PageRequest(0, 10));
        expect(userPage.getTotalElements(), 1);

        // Declared native, JQL and modifying queries.
        expect(await users.findByEmailNative('ada@example.com'), isNotNull);
        expect(await users.findByEmailJql('ada@example.com'), hasLength(1));
        expect(await users.setActive(1, false), 1);
        await users.deleteInactive(true);

        // Fragment method: delegated to the injected implementation.
        final fragmentUsers = await users.searchByDomain('example.com');
        expect(fragmentUsers.single.email, 'fragment@example.com');

        // Abstract class contract: transitive root, multiple roots, paging,
        // Set result, derived delete and an inherited default method.
        final account = await accounts.findByEmail('account@example.com');
        expect(account, isNotNull);
        expect(account!.email, 'account@example.com');
        expect(await accounts.existsByEmail('account@example.com'), isTrue);
        expect(await accounts.findByActiveTrue(), hasLength(1));

        final accountPage =
            await accounts.findByEmailIsNotNull(PageRequest(0, 10));
        expect(accountPage.getTotalElements(), 1);
        expect(accountPage.getContent(), hasLength(1));

        expect(await accounts.deleteByEmail('account@example.com'), 1);
        expect(await accounts.findActiveAccounts(), hasLength(1));
        expect(accounts.settings.label, 'runtime');
        expect(
          identical(accounts, await context.get(Class<AccountRepository>())),
          isFalse,
          reason: 'the contract is prototype scoped',
        );

        // Cardinality: a required single with no rows fails explicitly, while
        // a nullable single returns null.
        config.client.responder = (sql, parameters) =>
            parameters.contains('missing@example.com') ? const [] : null;

        await expectLater(
          users.getByEmail('missing@example.com'),
          throwsA(isA<EmptyResultDataAccessException>()),
        );
        expect(await users.findByEmail('missing@example.com'), isNull);

        // @Primary picks the generated repository over the hand-written one.
        final primary = await context.get(Class<PrimaryRepository>());
        expect(primary.runtimeType.toString(), contains('JLData'));
        // @Profile keeps the dev repository out of the default context.
        expect(await context.containsType(Class<DevRepository>()), isFalse);

        // Every call really reached the recording driver.
        expect(config.client.statements, isNotEmpty);
        expect(
          config.client.statements.any((sql) => sql.contains('email_address')),
          isTrue,
        );
        expect(
          config.client.statements.any((sql) => sql.contains('account_email')),
          isTrue,
        );
      } finally {
        await context!.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'profile-scoped repositories activate with the dev profile',
    () async {
      final application = JetleafApplication(DataProxyApplication())
        ..setAotRegistrar(registerTestGeneratedArtifacts)
        ..setAdditionalProfiles({'dev'});
      final context = await application.create(
        const ['--jetleaf.application.type=none'],
        null,
      );
      expect(context, isNotNull);

      try {
        expect(
          context!.getEnvironment().getActiveProfiles(),
          contains('dev'),
        );
        expect(
          context.getPodFactory().containsDefinition('devRepository'),
          isTrue,
        );
        final repository = await context.get(Class<DevRepository>());
        expect(await repository.findByEmail('ada@example.com'), isNotNull);
      } finally {
        await context!.close();
      }
    },
    skip: 'AOT pod registration runs during bootstrap, before active profiles '
        'are available. Requires deferred/conditional pod registration.',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
