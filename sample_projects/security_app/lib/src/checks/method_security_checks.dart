import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';

import '../domain/document.dart';
import '../service/document_service.dart';
import 'check.dart';

/// Exercises real method interception on the proxied [DocumentService].
///
/// Every call runs inside a zone-bound [SecurityContextHolder] context, exactly
/// as a request handler would establish it. Both the allow and the deny path of
/// each annotation family are asserted.
class MethodSecurityChecks implements CheckGroup {
  final DocumentService _service;
  final MethodSecurityMetadataSource _metadataSource;

  MethodSecurityChecks(this._service, this._metadataSource);

  @override
  String obtainName() => 'Method security in the running application';

  Authentication _authentication(String name, List<String> authorities) =>
      UsernamePasswordAuthenticationToken.authenticated(
        principal: SecurityUser.withRoles(username: name, roles: authorities),
        authorities: {for (final authority in authorities) SimpleGrantedAuthority(authority)},
      );

  Future<T> _as<T>(Authentication authentication, Future<T> Function() body) {
    return SecurityContextHolder.runWithContext(() {
      SecurityContextHolder.updateContext(SecurityContext(authentication));
      return body();
    });
  }

  @override
  Future<void> run(CheckRunner runner) async {
    final alice = _authentication('alice', ['ROLE_USER', 'ROLE_EDITOR']);
    final bob = _authentication('bob', ['ROLE_USER']);
    final admin = _authentication('admin', ['ROLE_ADMIN']);
    final auditor = _authentication('auditor', ['ROLE_AUDITOR']);

    await runner.check('method-security family switches come from the entry class annotation', () {
      final source = _metadataSource;
      runner.ensure(
        source is EnablementAwareMethodSecurityMetadataSource && source.obtainSecuredEnabled(),
        '@Secured checks are enabled',
      );
      runner.ensure(
        source is EnablementAwareMethodSecurityMetadataSource && source.obtainJsr250Enabled(),
        '@RolesAllowed checks are enabled',
      );
    });

    late Document aliceDocument;
    late Document bobDocument;
    await _as(alice, () async {
      aliceDocument = await _service.createDocument('alice plan');
    });
    await _as(bob, () async {
      bobDocument = await _service.createDocument('bob notes');
    });

    await runner.check('@PreAuthorize allows the owner and denies a foreign owner', () async {
      await _as(alice, () async {
        final document = await _service.readDocument(aliceDocument.id, 'alice');
        runner.ensure(document.owner == 'alice', 'owner path allowed');
      });
      try {
        await _as(bob, () => _service.readDocument(aliceDocument.id, 'alice'));
        runner.ensure(false, 'a foreign owner must be denied');
      } on AccessDeniedException {
        // Expected.
      }
    });

    await runner.check('@PreAuthorize honours an editor role', () async {
      await _as(alice, () async {
        final document = await _service.readDocument(bobDocument.id, 'bob');
        runner.ensure(document.owner == 'bob', 'editor may read any document');
      });
    });

    await runner.check('@PostAuthorize checks the returned object', () async {
      await _as(alice, () async {
        final document = await _service.loadOwned(aliceDocument.id);
        runner.ensure(document.id == aliceDocument.id, 'owner allowed');
      });
      try {
        await _as(alice, () => _service.loadOwned(bobDocument.id));
        runner.ensure(false, 'returning a foreign document must be denied');
      } on AccessDeniedException {
        // Expected.
      }
    });

    await runner.check('@Secured enforces authority lists', () async {
      await _as(admin, () => _service.archive(bobDocument.id));
      runner.ensure(await _service.find(bobDocument.id) == null, 'admin archived the document');
      try {
        await _as(alice, () => _service.archive(aliceDocument.id));
        runner.ensure(false, 'a non-admin must be denied');
      } on AccessDeniedException {
        // Expected.
      }
    });

    await runner.check('@RolesAllowed enforces role lists', () async {
      final count = await _as(auditor, () => _service.countAll());
      runner.ensure(count >= 1, 'auditor may count');
      try {
        await _as(alice, () => _service.countAll());
        runner.ensure(false, 'a non-auditor must be denied');
      } on AccessDeniedException {
        // Expected.
      }
    });

    await runner.check('@PreFilter validates every element', () async {
      final allowed = await _as(alice, () => _service.countOwned([aliceDocument]));
      runner.ensure(allowed == 1, 'owned elements pass');
      try {
        await _as(alice, () => _service.countOwned([aliceDocument, bobDocument]));
        runner.ensure(false, 'a foreign element must deny the call');
      } on AccessDeniedException {
        // Expected.
      }
    });

    await runner.check('@PostFilter removes elements the caller does not own', () async {
      final visible = await _as(alice, () => _service.visibleDocuments());
      runner.ensure(visible.every((document) => document.owner == 'alice'), 'only owned documents remain');
    });

    await runner.check('@AuthorizeReturnObject checks the returned object', () async {
      await _as(alice, () async {
        final document = await _service.loadAuthorized(aliceDocument.id);
        runner.ensure(document.owner == 'alice', 'owner allowed');
      });
      late Document fresh;
      await _as(bob, () async {
        fresh = await _service.createDocument('bob fresh');
      });
      try {
        await _as(alice, () => _service.loadAuthorized(fresh.id));
        runner.ensure(false, 'a foreign returned object must be denied');
      } on AccessDeniedException {
        // Expected.
      }
    });

    await runner.check('@SecurityParameter renames the expression variable', () async {
      final value = await _as(alice, () => _service.byRenamedParameter(7));
      runner.ensure(value == 'document-7', 'renamed argument matched');
      try {
        await _as(alice, () => _service.byRenamedParameter(8));
        runner.ensure(false, 'a non-matching argument must be denied');
      } on AccessDeniedException {
        // Expected.
      }
    });

    await runner.check('@AuthenticationPrincipal binds the principal for the expression', () async {
      final mallory = SecurityUser.withRoles(username: 'mallory', roles: ['ROLE_USER']);
      final name = await _as(alice, () => _service.principalName(mallory));
      runner.ensure(name == 'mallory', 'the invocation still receives the supplied argument');
    });

    await runner.check('@CurrentSecurityContext binds the context for the expression', () async {
      final anonymous = AnonymousAuthenticationToken();
      final name = await _as(alice, () => _service.contextName(anonymous));
      runner.ensure(name == 'anonymousUser', 'the invocation still receives the supplied argument');
    });
  }
}
