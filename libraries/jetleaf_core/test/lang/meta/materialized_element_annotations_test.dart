// ignore_for_file: deprecated_member_use_from_same_package

import 'package:jetleaf_core/context.dart' show PodFactoryPostProcessor, PodPostProcessorManager;
import 'package:jetleaf_core/core.dart' show EntryApplicationAware;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:test/test.dart';

/// Switch-carrying annotation fixture, shaped like a class-level
/// enablement annotation (`@EnableMethodSecurity(...)`).
class EnableProbe {
  final bool securedEnabled;
  final bool jsr250Enabled;
  final String value;

  const EnableProbe({this.securedEnabled = false, this.jsr250Enabled = false, this.value = ''});
}

/// Method-level annotation fixture (`@PreAuthorize`-shaped).
class GuardProbe {
  final String value;

  const GuardProbe(this.value);
}

class ProbeEntry {
  const ProbeEntry();
}

/// Records whether the entry application class arrived before
/// `postProcessFactory` ran.
class _EntryProbeProcessor implements PodFactoryPostProcessor, EntryApplicationAware {
  Class<Object>? entryApplication;
  bool entryApplicationSetBeforePostProcess = false;

  @override
  void setEntryApplication(Class<Object> entryApplication) {
    this.entryApplication = entryApplication;
  }

  @override
  Future<void> postProcessFactory(ConfigurableListablePodFactory podFactory) async {
    entryApplicationSetBeforePostProcess = entryApplication != null;
  }
}

StandardLibraryDeclaration _library() => StandardLibraryDeclaration(
      uri: 'package:probe/probe.dart',
      name: 'probe',
      isPublic: true,
      isSynthetic: false,
      parentPackage: MaterialPackage(
        name: 'probe',
        version: '0.0.0',
        isRootPackage: true,
        filePath: null,
        rootUri: null,
        dependencies: const [],
        devDependencies: const [],
        jetleafDependencies: const [],
      ),
    );

StandardLinkDeclaration _link(String name, String qualifiedName) => StandardLinkDeclaration(
      name: name,
      type: Object,
      pointerType: Object,
      qualifiedName: qualifiedName,
      isPublic: true,
      isSynthetic: false,
    );

StandardAnnotationDeclaration _annotation(String name, Map<String, dynamic> userProvidedValues) =>
    StandardAnnotationDeclaration(
      linkDeclaration: _link(name, 'package:probe/probe.dart.$name'),
      instance: null,
      isPublic: true,
      isSynthetic: false,
      name: name,
      type: Object,
      fields: const {},
      userProvidedValues: userProvidedValues,
    );

const String _owner = 'package:probe/probe.dart.ProbeEntry';

void main() {
  group('Materialized element annotations (AOT parity)', () {
    setUp(() {
      MaterializedLibrary.registerAnnotationInstanceResolver((name, values) {
        if (name == 'EnableProbe') {
          return EnableProbe(
            securedEnabled: values['securedEnabled'] == true,
            jsr250Enabled: values['jsr250Enabled'] == true,
            value: '${values['value'] ?? ''}',
          );
        }
        if (name == 'GuardProbe') {
          return GuardProbe('${values['value'] ?? values[r'$0'] ?? ''}');
        }
        return null;
      });
      MaterializedLibrary.registerElementAnnotations({
        MaterializedLibrary.classAnnotationKey(_owner): [
          _annotation('EnableProbe', {'securedEnabled': true, 'jsr250Enabled': true}),
        ],
        MaterializedLibrary.methodAnnotationKey(_owner, 'guarded'): [
          _annotation('GuardProbe', {'value': "hasRole('ADMIN')"}),
        ],
        MaterializedLibrary.fieldAnnotationKey(_owner, 'label'): [
          _annotation('GuardProbe', {'value': 'field-guard'}),
        ],
        MaterializedLibrary.constructorAnnotationKey(_owner, ''): [
          _annotation('GuardProbe', {'value': 'ctor-guard'}),
        ],
        MaterializedLibrary.parameterAnnotationKey(_owner, 'method', 'guarded', 0): [
          _annotation('GuardProbe', {'value': 'param-guard'}),
        ],
      });
    });

    tearDown(() {
      MaterializedLibrary.registerAnnotationInstanceResolver(null);
    });

    Class<ProbeEntry> entryClass() {
      final declaration = StandardClassDeclaration(
        name: 'ProbeEntry',
        type: ProbeEntry,
        library: _library(),
        qualifiedName: _owner,
        isPublic: true,
        isSynthetic: true,
      );
      return Class<ProbeEntry>.declared(declaration, ProtectionDomain.current());
    }

    test('synthetic class declaration surfaces registered class annotation', () {
      final entry = entryClass();

      expect(entry.hasDirectAnnotation<EnableProbe>(), isTrue);
      final enable = entry.getDirectAnnotation<EnableProbe>();
      expect(enable, isNotNull);
      expect(enable!.securedEnabled, isTrue);
      expect(enable.jsr250Enabled, isTrue);
      expect(entry.getAnnotation<EnableProbe>(), isNotNull);
      expect(
        entry.getAllDirectAnnotations().map((a) => a.getDeclaration().getName()),
        contains('EnableProbe'),
      );
    });

    test('declared annotations are not duplicated by generated registrations', () {
      final declaration = StandardClassDeclaration(
        name: 'ProbeEntry',
        type: ProbeEntry,
        library: _library(),
        qualifiedName: _owner,
        isPublic: true,
        isSynthetic: true,
        annotations: [
          _annotation('EnableProbe', {'securedEnabled': true, 'jsr250Enabled': true}),
        ],
      );
      final entry = Class<ProbeEntry>.declared(declaration, ProtectionDomain.current());

      final matches = entry
          .getAllDirectAnnotations()
          .where((a) => a.getDeclaration().getName() == 'EnableProbe')
          .toList();
      expect(matches, hasLength(1));
    });

    test('method, field, constructor, and parameter annotations resolve', () {
      final pd = ProtectionDomain.current();
      final ownerLink = _link('ProbeEntry', _owner);

      final methodDeclaration = StandardMethodDeclaration(
        name: 'guarded',
        type: Object,
        isPublic: true,
        isSynthetic: true,
        returnType: _link('void', 'dart:core.void'),
        parentClass: ownerLink,
        parameters: [
          StandardParameterDeclaration(
            name: 'who',
            type: Object,
            typeDeclaration: _link('String', 'dart:core.String'),
            isPublic: true,
            isSynthetic: true,
            index: 0,
          ),
        ],
      );
      final method = Method.declared(methodDeclaration, pd);
      expect(method.hasDirectAnnotation<GuardProbe>(), isTrue);
      expect(method.getDirectAnnotation<GuardProbe>()!.value, "hasRole('ADMIN')");
      final parameter = method.getParameters().single;
      expect(parameter.getDirectAnnotation<GuardProbe>()!.value, 'param-guard');

      final fieldDeclaration = StandardFieldDeclaration(
        name: 'label',
        type: Object,
        linkDeclaration: _link('String', 'dart:core.String'),
        isPublic: true,
        isSynthetic: true,
      );
      final field = Field.declared(fieldDeclaration, entryClass().getClassDeclaration(), pd);
      expect(field.getDirectAnnotation<GuardProbe>()!.value, 'field-guard');

      final constructorDeclaration = StandardConstructorDeclaration(
        name: '',
        type: ProbeEntry,
        isPublic: true,
        isSynthetic: true,
        parentClass: ownerLink,
      );
      final constructor = Constructor.declared(constructorDeclaration, pd);
      expect(constructor.getDirectAnnotation<GuardProbe>()!.value, 'ctor-guard');
    });

    test('entry application class is delivered before postProcessFactory', () async {
      final entry = entryClass();
      final processor = _EntryProbeProcessor();
      final manager = PodPostProcessorManager(DefaultListablePodFactory())
        ..entryApplicationClass = entry;

      await manager.invokePodFactoryPostProcessor([processor]);

      expect(processor.entryApplicationSetBeforePostProcess, isTrue);
      expect(processor.entryApplication, same(entry));
    });
  });
}
