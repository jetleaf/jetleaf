import 'package:jetleaf_web_security/jetleaf_web_security.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

void main() {
  group('HeaderClientCertificateExtractor', () {
    test('reads the configured header and ignores blank values', () {
      const extractor = HeaderClientCertificateExtractor();
      final request = MockServerHttpRequest(
        headers: {'X-Client-Cert': r' $  '},
      );

      expect(extractor.extract(request), r'$');
      expect(
        extractor.extract(
          MockServerHttpRequest(headers: {'X-Client-Cert': '   '}),
        ),
        isNull,
      );
      expect(extractor.extract(MockServerHttpRequest()), isNull);
    });
  });

}
