// test/persistence/managed_collection_entities.dart
//
// Entities used by the managed-collection tests. They are picked up by
// `dart run jetleaf_tools build --test` and registered in the test AOT
// registry so the persistence context can reflect over them.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

@Entity()
@Table(name: 'test_authors')
class TestAuthor {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @OneToMany(
    targetEntity: ClassType<TestBook>(),
    mappedBy: 'author',
    cascade: [CascadeType.persist],
    orphanRemoval: true,
  )
  List<TestBook> books = [];

  @OneToMany(
    targetEntity: ClassType<TestBook>(),
    mappedBy: 'editor',
    cascade: [CascadeType.persist],
  )
  List<TestBook> drafts = [];

  TestAuthor();
}

@Entity()
@Table(name: 'test_libraries')
class TestLibrary {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @ElementCollection()
  @CollectionTable(name: 'test_library_tags', joinColumn: 'library_id', valueColumn: 'tag')
  List<String> tags = [];

  @ElementCollection()
  @CollectionTable(name: 'test_library_codes', joinColumn: 'library_id', valueColumn: 'code')
  Set<String> codes = {};

  @ElementCollection()
  @CollectionTable(name: 'test_library_labels', joinColumn: 'library_id', valueColumn: 'label')
  @MappedCollection(name: 'label_key')
  Map<String, String> labels = {};

  @ManyToMany(
    targetEntity: ClassType<TestBook>(),
    joinTable: 'test_library_books',
    joinColumn: 'library_id',
    inverseJoinColumn: 'book_id',
    cascade: [CascadeType.persist],
  )
  List<TestBook> books = [];

  TestLibrary();
}

@Entity()
@Table(name: 'test_books')
class TestBook {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? title;

  @ManyToOne(targetEntity: ClassType<TestAuthor>(), joinColumn: 'author_id')
  TestAuthor? author;

  @ManyToOne(targetEntity: ClassType<TestAuthor>(), joinColumn: 'editor_id')
  TestAuthor? editor;

  @ManyToMany(
    targetEntity: ClassType<TestLibrary>(),
    mappedBy: 'books',
  )
  List<TestLibrary> libraries = [];

  TestBook();
}

@Entity()
@Table(name: 'test_nodes')
class TestNode {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @ManyToOne(
    targetEntity: ClassType<TestNode>(),
    joinColumn: 'parent_id',
    cascade: [CascadeType.persist, CascadeType.remove],
  )
  TestNode? parent;

  @OneToMany(
    targetEntity: ClassType<TestNode>(),
    mappedBy: 'parent',
    cascade: [CascadeType.persist, CascadeType.remove],
  )
  List<TestNode> children = [];

  TestNode();
}

class TestGeoPoint {
  String? latitude;
  String? longitude;

  TestGeoPoint();
}

@Entity()
@Table(name: 'test_places')
class TestPlace {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @Embedded()
  TestGeoPoint? location;

  TestPlace();
}