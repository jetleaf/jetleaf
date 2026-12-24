import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/annotation.dart';

import '../domain/portal_documents.dart';
import '../service/document_service.dart';

/// Exposes [DocumentService] over the API so the method-security decisions are
/// observable over HTTP.
@RestController()
class DocumentController {
  final DocumentService documents;

  /// Creates the controller.
  const DocumentController(this.documents);

  /// Lists documents through `@PreAuthorize`.
  @GetMapping(path: '/api/documents/visible')
  Future<List<Map<String, Object?>>> visible() async =>
      (await documents.listVisible()).map((document) => document.toJson()).toList();

  /// Reads one document through `@PostAuthorize`.
  @GetMapping(path: '/api/documents/{id}/owned')
  Future<Map<String, Object?>> owned(@PathVariable(value: 'id') String id) async =>
      (await documents.readOwned(id)).toJson();

  /// Administrator-only note through `@Secured`.
  @GetMapping(path: '/api/documents/admin-note')
  Future<Map<String, Object?>> adminNote() async => {'note': await documents.adminNote()};

  /// Auditor-only note through `@RolesAllowed`.
  @GetMapping(path: '/api/documents/audit-note')
  Future<Map<String, Object?>> auditNote() async => {'note': await documents.auditNote()};

  /// Filters the request list through `@PreFilter`.
  @GetMapping(path: '/api/documents/only-mine')
  Future<Map<String, Object?>> onlyMine(@RequestParam(value: 'names') String names) async {
    final filtered = await documents.onlyMine(names.split(','));
    return {'kept': filtered};
  }

  /// Filters the return list through `@PostFilter`.
  @GetMapping(path: '/api/documents/redacted')
  Future<List<String>> redacted() => documents.redacted();

  /// Checks an ACL permission through `hasPermission`.
  @GetMapping(path: '/api/documents/{id}/permission')
  Future<Map<String, Object?>> permission(@PathVariable(value: 'id') String id) async {
    final document = PortalDocuments.findById(id) ?? PortalDocuments.ALICE_REPORT;
    return (await documents.readWithPermission(document)).toJson();
  }

  /// Binds `@AuthenticationPrincipal`.
  @GetMapping(path: '/api/documents/principal')
  Future<Map<String, Object?>> principal(@AuthenticationPrincipal() Map<String, Object?> principal) async =>
      {'principal': await documents.principalName(principal)};

  /// Binds `@CurrentSecurityContext`.
  @GetMapping(path: '/api/documents/context')
  Future<Map<String, Object?>> context() async => {'name': await documents.contextName(_name())};

  /// Binds `@SecurityParameter`.
  @GetMapping(path: '/api/documents/renamed')
  Future<Map<String, Object?>> renamed(@RequestParam(value: 'id') String id) async => {'id': await documents.renamed(id)};

  /// Checks the returned object through `@AuthorizeReturnObject`.
  @GetMapping(path: '/api/documents/{id}/authorized')
  Future<Map<String, Object?>> authorized(@PathVariable(value: 'id') String id) async =>
      (await documents.loadAuthorized(id)).toJson();

  /// The current principal name.
  String _name() => SecurityContextHolder.obtainContext().authentication?.obtainName() ?? 'anonymous';
}
