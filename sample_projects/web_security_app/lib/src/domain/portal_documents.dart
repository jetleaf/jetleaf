import '../domain/portal_document.dart';

/// The document catalog used by the portal.
abstract final class PortalDocuments {
  /// A report owned by alice.
  static const PortalDocument ALICE_REPORT = PortalDocument(
    id: 'report-q1',
    title: 'Q1 Report',
    owner: 'alice',
    classification: 'internal',
    body: 'Quarterly numbers',
  );

  /// A budget owned by bob.
  static const PortalDocument BOB_BUDGET = PortalDocument(
    id: 'budget-2026',
    title: 'Budget 2026',
    owner: 'bob',
    classification: 'internal',
    body: 'Planned spend',
  );

  /// A secret document owned by alice.
  static const PortalDocument ALICE_SECRET = PortalDocument(
    id: 'secret-plan',
    title: 'Contingency plan',
    owner: 'alice',
    classification: 'secret',
    body: 'Do not leak',
  );

  /// Every document.
  static const List<PortalDocument> ALL = [ALICE_REPORT, BOB_BUDGET, ALICE_SECRET];

  const PortalDocuments._();

  /// Returns the document with [id], or `null`.
  static PortalDocument? findById(String id) {
    for (final document in ALL) {
      if (document.id == id) return document;
    }
    return null;
  }
}
