import 'package:jetleaf_data/annotation.dart';

@Entity()
@Table(name: 'addresses')
class Address {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  String? city;

  Address();
}
