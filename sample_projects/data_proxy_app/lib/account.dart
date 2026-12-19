import 'package:jetleaf_data/annotation.dart';

@Entity()
@Table(name: 'accounts')
class Account {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Column(name: 'account_email', unique: true)
  String? email;

  bool? active;

  Account();
}
