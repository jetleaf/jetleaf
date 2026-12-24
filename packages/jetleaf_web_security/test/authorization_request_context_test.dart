import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';
import 'package:test/test.dart';

import 'helpers/mock_http.dart';

void main() {
  group('RequestAuthorizationContext', () {
    test('RequestAuthorizationContext exposes the neutral contracts', () {
      final context = RequestAuthorizationContext(
        MockServerHttpRequest(path: '/api/users'),
        variables: {'id': '42'},
      );

      expect(context, isA<SecurityRequestContext>());
      expect(context.obtainRequest(), isA<SecurityRequest>());
      expect(context.obtainRequest().obtainRequestURI().path, '/api/users');
      expect(context.obtainVariables(), {'id': '42'});
    });
  });
}
