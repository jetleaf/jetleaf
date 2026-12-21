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

  TestBook();
}
