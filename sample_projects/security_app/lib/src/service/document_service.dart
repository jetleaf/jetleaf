import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/annotation.dart';
import 'package:jetleaf_security/core.dart';

import '../domain/document.dart';
import '../repository/document_repository.dart';

/// Document operations guarded by declarative method security.
///
/// Every method is asynchronous because the generated proxy intercepts methods
/// that return a `Future` or `void`. The annotations are enforced by the
/// before/after method interceptors the framework registers when
/// `@EnableMethodSecurity` is present.
@Service()
class DocumentService {
  final DocumentRepository _repository;

  DocumentService(this._repository);

  int _nextId = 1;

  /// Creates a document owned by the current principal.
  Future<Document> createDocument(String title) async {
    final owner = SecurityContextHolder.obtainContext().authentication?.obtainName() ?? 'anonymous';
    final document = Document(id: _nextId++, title: title, owner: owner);
    _repository.save(document);
    return document;
  }

  /// Finds a document without authorization, for test setup and reporting.
  Future<Document?> find(int id) async => _repository.findById(id);

  /// Returns a document the caller owns or may edit.
  @PreAuthorize("hasRole('EDITOR') or #owner == authentication.name")
  Future<Document> readDocument(int id, String owner) async {
    final document = _repository.findById(id);
    if (document == null) {
      throw IllegalArgumentException('No document with id $id');
    }
    return document;
  }

  /// Returns a document only when the caller owns it.
  @PostAuthorize('returnObject.owner == authentication.name')
  Future<Document> loadOwned(int id) async {
    final document = _repository.findById(id);
    if (document == null) {
      throw IllegalArgumentException('No document with id $id');
    }
    return document;
  }

  /// Administrative archive, restricted to admins.
  @Secured(['ROLE_ADMIN'])
  Future<void> archive(int id) async {
    _repository.delete(id);
  }

  /// Audit summary, restricted to auditors.
  @RolesAllowed(['AUDITOR'])
  Future<int> countAll() async => _repository.count();

  /// Counts the supplied documents after a per-element pre-filter.
  @PreFilter('filterObject.owner == authentication.name')
  Future<int> countOwned(List<Document> documents) async => documents.length;

  /// Returns only the documents the caller owns.
  @PostFilter('filterObject.owner == authentication.name')
  Future<List<Document>> visibleDocuments() async => _repository.findAll();

  /// Returns a document whose owner is checked after invocation.
  @AuthorizeReturnObject('returnObject.owner == authentication.name')
  Future<Document> loadAuthorized(int id) async {
    final document = _repository.findById(id);
    if (document == null) {
      throw IllegalArgumentException('No document with id $id');
    }
    return document;
  }

  /// Proves `@SecurityParameter` renames the expression variable.
  @PreAuthorize('#docId == 7')
  Future<String> byRenamedParameter(@SecurityParameter('docId') int id) async => 'document-$id';

  /// Proves `@AuthenticationPrincipal` binds the principal for expressions.
  @PreAuthorize("#user.username == authentication.name")
  Future<String> principalName(@AuthenticationPrincipal() SecurityUser user) async => user.obtainUsername();

  /// Proves `@CurrentSecurityContext` binds the security context for expressions.
  @PreAuthorize("#current.name == authentication.name")
  Future<String> contextName(@CurrentSecurityContext(expression: 'authentication') Authentication current) async =>
      current.obtainName();
}
