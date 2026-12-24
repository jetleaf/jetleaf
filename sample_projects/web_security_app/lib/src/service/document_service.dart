import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/annotation.dart';

import '../domain/portal_document.dart';
import '../domain/portal_documents.dart';

/// Business rules of the document portal.
///
/// Every guarded method carries a method-security annotation, so the framework
/// proxy enforces the rule before or after the body runs. The service is not
/// final: a final class cannot be proxied.
@Service()
class DocumentService {
  /// Lists every document; requires a user.
  @PreAuthorize("hasRole('USER')")
  Future<List<PortalDocument>> listVisible() async => PortalDocuments.ALL;

  /// Returns one document; the returned owner must be the caller.
  @PostAuthorize("returnObject.owner == authentication.name")
  Future<PortalDocument> readOwned(String id) async =>
      PortalDocuments.findById(id) ?? PortalDocuments.ALICE_REPORT;

  /// Administrator note.
  @Secured(['ROLE_ADMIN'])
  Future<String> adminNote() async => 'admin-note';

  /// Auditor note.
  @RolesAllowed(['AUDITOR'])
  Future<String> auditNote() async => 'audit-note';

  /// Checks every name in the list against the caller.
  ///
  /// The framework interceptor denies the invocation when one element fails
  /// the expression; it does not drop that element (see the report).
  @PreFilter("filterObject == authentication.name")
  Future<List<String>> onlyMine(List<String> names) async => names;

  /// Removes entries the caller may not see.
  @PostFilter("filterObject != 'secret'")
  Future<List<String>> redacted() async => ['public', 'secret'];

  /// Checks an ACL permission on the supplied document.
  @PreAuthorize("hasPermission(#document, 'read')")
  Future<PortalDocument> readWithPermission(PortalDocument document) async => document;

  /// Binds the authenticated principal into the method.
  @PreAuthorize("isAuthenticated()")
  Future<String> principalName(@AuthenticationPrincipal() Map<String, Object?> principal) async =>
      principal['sub']?.toString() ?? 'unknown';

  /// Binds the current security context into the method.
  @PreAuthorize("isAuthenticated()")
  Future<String> contextName(@CurrentSecurityContext(expression: 'authentication.name') String name) async => name;

  /// Renames a parameter for the security expression.
  @PreAuthorize("#documentId == 'abc'")
  Future<String> renamed(@SecurityParameter('documentId') String id) async => id;

  /// Checks the returned object itself.
  @AuthorizeReturnObject('returnObject.owner == authentication.name')
  Future<PortalDocument> loadAuthorized(String id) async =>
      PortalDocuments.findById(id) ?? PortalDocuments.ALICE_REPORT;
}
