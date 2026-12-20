import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:test/test.dart';

void main() {
  group('InMemoryArtifactSink', () {
    test('scopes writes and deletes to the owner', () async {
      final sink = InMemoryArtifactSink();

      await sink.write(relativePath: 'a.txt', content: 'a', owner: 'a');
      await sink.write(relativePath: 'b.txt', content: 'b', owner: 'b');

      expect(await sink.delete(relativePath: 'b.txt', owner: 'a'), isFalse);
      expect(sink.read('b.txt'), 'b');

      expect(await sink.delete(relativePath: 'a.txt', owner: 'a'), isTrue);
      expect(sink.read('a.txt'), isNull);
      expect(sink.listOwned('b'), {'b.txt'});
    });

    test('overwrites content but keeps the owner', () async {
      final sink = InMemoryArtifactSink();

      await sink.write(relativePath: 'x.txt', content: 'one', owner: 'a');
      await sink.write(relativePath: 'x.txt', content: 'two', owner: 'a');

      expect(sink.read('x.txt'), 'two');
      expect(sink.listOwned('a'), {'x.txt'});
    });
  });

  group('CollectingDiagnosticSink', () {
    test('tracks errors separately from warnings', () {
      final sink = CollectingDiagnosticSink();

      sink.reportWarning('W1', 'careful');
      expect(sink.hasErrors(), isFalse);

      sink.reportError('E1', 'broken');
      expect(sink.hasErrors(), isTrue);
      expect(sink.readDiagnostics().map((diagnostic) => diagnostic.code), [
        'W1',
        'E1',
      ]);
    });
  });
}
