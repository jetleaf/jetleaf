// sample_projects/data_app/lib/data_application.dart

import 'package:jetleaf/jetleaf.dart';

import 'domain/entities.dart';
import 'domain/repositories.dart';
import 'user_service.dart';

/// A normal Jetleaf application: one starter class with its dependencies
/// injected by the container.
@JetleafApplicationStarter()
class DataApplication implements CommandLineRunner {
  final UserService _users;
  final NamedRecordRepository _namedRecords;
  final AnimalRepository _animals;
  final DogRepository _dogs;
  final VehicleRepository _vehicles;
  final CarRepository _cars;
  final PaymentRepository _payments;
  final CardPaymentRepository _cardPayments;

  DataApplication(
    this._users,
    this._namedRecords,
    this._animals,
    this._dogs,
    this._vehicles,
    this._cars,
    this._payments,
    this._cardPayments,
  );

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final email = 'new-${DateTime.now().microsecondsSinceEpoch}@example.com';
    final created = await _users.register(email, 'New User');
    print('Created user: ${created.id}');

    final found = await _users.findByEmail('proxy@example.com');
    print('Found user: ${found?.email}');

    final older = await _users.olderThan(10);
    print('Users older than 10: ${older.length}');

    final named = await _namedRecords.byLabel('missing');
    print('Named query rows: ${named.length}');

    await _checkInheritance();
  }

  /// Exercises the three inheritance storage models end to end.
  ///
  /// Single-table: a `Dog` saved through its own repository must come back as a
  /// `Dog` from a root `Animal` query, and a subtype-only predicate (`breed`)
  /// must resolve against the shared table.
  ///
  /// Table-per-class: a `Car` lives only in `cars`, yet the root `Vehicle`
  /// union must return it as a `Car`, and `findById` must reach it through the
  /// union. Updating and deleting it touches only `cars`, while a root delete
  /// fans out to every member table.
  ///
  /// Joined: `Payment` and `CardPayment` are written root then leaf with one
  /// shared identifier, updated table by table, and deleted leaf then root.
  Future<void> _checkInheritance() async {
    await _animals.deleteAll();
    final dog = await _dogs.save(Dog()
      ..species = 'canine'
      ..breed = 'collie');
    final animals = await _animals.findAll();
    print('Single-table polymorphic dogs: ${animals.whereType<Dog>().length}');
    print('Single-table id preserved: ${animals.any((animal) => animal.id == dog.id)}');
    final collies = await _dogs.findByBreed('collie');
    print('Single-table subtype rows: ${collies.length}');

    await _vehicles.deleteAll();
    final car = await _cars.save(Car()
      ..label = 'sedan'
      ..model = 'model-s');
    final vehicles = await _vehicles.findAll();
    print('Table-per-class polymorphic cars: ${vehicles.whereType<Car>().length}');
    final vehicleById = await _vehicles.findById(car.id!);
    print('Table-per-class findById: ${vehicleById.runtimeType}');
    car.model = 'model-3';
    await _cars.save(car);
    final models = await _cars.findByModel('model-3');
    print('Table-per-class update rows: ${models.length}');
    await _cars.delete(car);
    print('Table-per-class delete rows: ${(await _cars.findByModel('model-3')).length}');

    await _payments.deleteAll();
    final card = await _cardPayments.save(CardPayment()
      ..reference = 'ref-joined'
      ..cardNumber = '4111');
    final cards = await _cardPayments.findByCardNumber('4111');
    print('Joined insert read: ${cards.map((card) => '${card.cardNumber}/${card.reference}').join()}');
    final polymorphic = await _payments.findById(card.id!);
    print('Joined polymorphic read: ${polymorphic.runtimeType}');
    card.cardNumber = '4222';
    await _cardPayments.save(card);
    print('Joined update rows: ${(await _cardPayments.findByCardNumber('4222')).length}');
    await _cardPayments.delete(card);
    print('Joined delete rows: ${(await _cardPayments.findByCardNumber('4222')).length}');
  }
}