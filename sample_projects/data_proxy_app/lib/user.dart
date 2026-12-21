import 'package:jetleaf_data/annotation.dart';

import './address.dart';

@Entity()
@Table(name: 'users')
class User {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.autoIncrement)
  int? id;

  @Column(name: 'email_address', unique: true)
  String? email;

  String? name;
  bool? active;
  int? age;

  @ManyToOne(joinColumn: 'address_id')
  Address? address;

  User();
}