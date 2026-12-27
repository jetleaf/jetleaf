import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// A collaborative document owned by one user.
///
/// The identity used by ACL checks is [id]; [owner] is the principal name that
/// owns the document and is also the implicit ACL owner.
class Document with EqualsAndHashCode {
  /// Stable document identifier.
  final int id;

  /// Human-readable title.
  final String title;

  /// Username of the document owner.
  final String owner;

  /// Creates a document.
  const Document({required this.id, required this.title, required this.owner});

  /// Returns a copy with the supplied fields replaced.
  Document copyWith({String? title, String? owner}) =>
      Document(id: id, title: title ?? this.title, owner: owner ?? this.owner);

  @override
  List<Object?> equalizedProperties() => [runtimeType, id, title, owner];

  @override
  String toString() => 'Document(id: $id, title: $title, owner: $owner)';
}
