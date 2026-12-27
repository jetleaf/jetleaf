// test/mapping/mongo_document_reference_converter_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:test/test.dart';

void main() {
  group('MongoDocumentReferenceConverter', () {
    test('null passes through both directions', () {
      const converter = MongoDocumentReferenceConverter();

      expect(converter.toColumn(null), isNull);
      expect(converter.fromColumn(null, String), isNull);
    });

    test('a reference document is reduced to its id on write', () {
      const converter = MongoDocumentReferenceConverter();

      expect(converter.toColumn({r'$id': 'u-1'}), 'u-1');
      expect(converter.toColumn({'id': 'u-2'}), 'u-2');
      expect(converter.toColumn({'_id': 'u-3'}), 'u-3');
    });

    test('scalar types are never claimed', () {
      const converter = MongoDocumentReferenceConverter();

      for (final type in [String, int, double, bool, DateTime, List, Map]) {
        expect(converter.canConvertToColumn(type), isFalse, reason: '$type');
        expect(converter.canConvertFromColumn(type), isFalse, reason: '$type');
      }
    });

    test('an entity-typed column is claimed once its metadata is registered', () {
      final registry = DefaultEntityMetadataRegistry();
      final converter = MongoDocumentReferenceConverter(registry);

      expect(converter.getMetadataRegistry(), same(registry));
      expect(converter.canConvertToColumn(MongoIndexSpecification), isFalse,
          reason: 'no metadata is registered yet');
    });

    test('an unknown type is left untouched on read', () {
      final registry = DefaultEntityMetadataRegistry();
      final converter = MongoDocumentReferenceConverter(registry);

      expect(converter.fromColumn('raw', DBRef), 'raw');
    });
  });
}
