import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// A document held by the portal.
///
/// Documents are the protected domain objects of the sample: each one has an
/// owner, a classification and a body. Access to them is decided both at the
/// request level (URL rules) and at the method level (`@PreAuthorize`,
/// `@PostAuthorize`, `@PostFilter` and `hasPermission`).
class PortalDocument with EqualsAndHashCode {
  /// Stable identifier used in URLs.
  final String id;

  /// Human-readable title.
  final String title;

  /// Username of the owner.
  final String owner;

  /// Classification such as `public`, `internal` or `secret`.
  final String classification;

  /// Document text.
  final String body;

  /// Creates a document.
  const PortalDocument({
    required this.id,
    required this.title,
    required this.owner,
    required this.classification,
    required this.body,
  });

  /// Returns a copy with the supplied fields replaced.
  PortalDocument copyWith({
    String? id,
    String? title,
    String? owner,
    String? classification,
    String? body,
  }) => PortalDocument(
    id: id ?? this.id,
    title: title ?? this.title,
    owner: owner ?? this.owner,
    classification: classification ?? this.classification,
    body: body ?? this.body,
  );

  /// Serializes the document for JSON responses.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'owner': owner,
    'classification': classification,
    'body': body,
  };

  @override
  List<Object?> equalizedProperties() => [runtimeType, id, title, owner, classification, body];
}
