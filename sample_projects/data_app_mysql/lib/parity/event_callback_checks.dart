// sample_projects/data_app_mysql/lib/parity/event_callback_checks.dart

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';

/// Captures events instead of dispatching them.
final class RecordingEventBus extends ApplicationEventBus {
  final List<ApplicationEvent> events = [];

  @override
  Future<void> onEvent(ApplicationEvent event) async => events.add(event);
}

final class UpperCaseNameCallback extends AbstractEntityCallback<AppUser>
    implements BeforeSaveCallback<AppUser> {
  @override
  AppUser onBeforeSave(AppUser entity, Object aggregateChange) {
    entity.displayName = entity.displayName?.toUpperCase();
    return entity;
  }
}

final class StampedAfterSaveCallback extends AbstractEntityCallback<AppUser>
    implements AfterSaveCallback<AppUser> {
  @override
  AppUser onAfterSave(AppUser entity, Object aggregateChange) {
    entity.scratch = 'after-save';
    return entity;
  }
}

Future<void> runEventAndCallbackChecks(Parity parity, ParityEnv env) async {
  parity.group('Domain events & entity callbacks');

  await parity.check('@DomainEvents publishes and @AfterDomainEventPublication runs', () async {
    final bus = RecordingEventBus();
    final publisher = DefaultDomainEventsPublisher(bus);

    final record = EventRecord()..name = 'created';
    await publisher.publish(record);

    parity.equal(bus.events.length, 1);
    parity.that(bus.events.single is EventRecordCreated, 'event type: ${bus.events.single.runtimeType}');
    parity.equal((bus.events.single as EventRecordCreated).name, 'created');
    parity.equal(record.afterPublication, 1, 'post-publication hook ran');

    final metadata = DomainEventsMetadata(
      events: [DomainEventMethod('domainEvents', (aggregate) => [EventRecordCreated(aggregate as EventRecord, 'manual')])],
      afterPublication: [DomainEventMethod('afterEvents', (aggregate) => (aggregate as EventRecord).afterEvents())],
    );
    final custom = DefaultDomainEventsPublisher(bus, metadataResolver: (_) => metadata);
    await custom.publish(record);
    parity.equal(bus.events.length, 2, 'metadata resolver override is used');
    parity.equal(record.afterPublication, 2);
  }, covers: ['DomainEvents', 'AfterDomainEventPublication', 'DomainEventsPublisher', 'DefaultDomainEventsPublisher', 'DomainEventsMetadata', 'DomainEventMethod']);

  await parity.check('EntityCallbacks invoke registered callbacks in order', () {
    final callbacks = DefaultEntityCallbacks([
      UpperCaseNameCallback(),
      StampedAfterSaveCallback(),
    ]);

    parity.equal(callbacks.callbacksOf<BeforeSaveCallback<AppUser>>().length, 1);

    final user = AppUser()
      ..email = 'ada@example.com'
      ..displayName = 'ada';
    final before = callbacks.invokeBeforeSave(user, 'change');
    parity.equal(before.displayName, 'ADA');

    final after = callbacks.invokeAfterSave(before, 'change');
    parity.equal(after.scratch, 'after-save');
  }, covers: ['EntityCallbacks', 'DefaultEntityCallbacks', 'BeforeSaveCallback', 'AfterSaveCallback', 'AbstractEntityCallback', 'EntityCallback']);

  await parity.check('non-matching callbacks are skipped', () {
    final callbacks = DefaultEntityCallbacks([UpperCaseNameCallback()]);
    final profile = AppProfile()..bio = 'hello';
    // AppProfile is not an AppUser: the callback must not be applied.
    final result = callbacks.invokeBeforeSave(profile, 'change');
    parity.equal(result.bio, 'hello');
  }, covers: ['EntityCallback.supports']);
}
