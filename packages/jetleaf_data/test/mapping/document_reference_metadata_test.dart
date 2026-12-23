// test/mapping/document_reference_metadata_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

void main() {
  EntityMetadata<Object> metadata({
    Map<String, Type> references = const {},
    Set<String> lazy = const {},
  }) =>
      EntityMetadata<Object>(
        entityClass: Class<Object>(null, PackageNames.DATA),
        entityType: Object,
        simpleName: 'Order',
        tableName: 'orders',
        columns: const [],
        relationships: const [],
        indexes: const [],
        fields: const {},
        documentReferences: references,
        lazyDocumentReferences: lazy,
      );

  group('document reference metadata', () {
    test('records the target type and lazy policy separately', () {
      final mapped = metadata(
        references: {'owner': Object},
        lazy: {'owner'},
      );

      expect(mapped.getDocumentReferenceTarget('owner'), Object);
      expect(mapped.isDocumentReference('owner'), isTrue);
      expect(mapped.isLazyDocumentReference('owner'), isTrue);
    });

    test('an eager reference is not lazy', () {
      final mapped = metadata(references: {'owner': Object});

      expect(mapped.isDocumentReference('owner'), isTrue);
      expect(mapped.isLazyDocumentReference('owner'), isFalse);
    });

    test('the lazy policy participates in equality', () {
      expect(
        metadata(references: {'owner': Object}, lazy: {'owner'}),
        isNot(metadata(references: {'owner': Object})),
      );
    });
  });
}
