import 'package:jetleaf_core/annotation.dart';

import '../domain/document.dart';

/// In-memory document store.
///
/// A real deployment would back this with a database; the sample keeps a map so
/// the security flows run without external infrastructure.
@Repository()
class DocumentRepository {
  final Map<int, Document> _documents = {};

  /// Stores or replaces [document].
  void save(Document document) => _documents[document.id] = document;

  /// Finds a document by id, or `null`.
  Document? findById(int id) => _documents[id];

  /// Returns every stored document.
  List<Document> findAll() => _documents.values.toList(growable: false);

  /// Removes a document by id.
  void delete(int id) => _documents.remove(id);

  /// Number of stored documents.
  int count() => _documents.length;
}
