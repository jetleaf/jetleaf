import 'dart:async';

import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/config.dart';
import 'package:jetleaf_security/filter.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:test/test.dart';

void main() {
  group('ObjectPostProcessor', () {
    test('the default processor returns the same object', () {
      const processor = ObjectPostProcessorImpl<Object>();
      final filter = _NoopFilter();

      expect(processor.postProcess(filter), same(filter));
    });

    test('every filter assembled into a chain is post-processed exactly once', () {
      final processor = _RecordingPostProcessor();
      final chain = (HttpSecurity()
            ..setObjectPostProcessor(processor)
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      final processedFilters = processor.processed.whereType<SecurityFilter>().toList();

      expect(processedFilters, hasLength(chain.filters.length));
      for (final filter in chain.filters) {
        expect(processedFilters.where((candidate) => identical(candidate, filter)), hasLength(1));
      }
      expect(processor.processed.whereType<SecurityFilterChain>(), hasLength(1));
    });

    test('a processor can replace a built object', () {
      final processor = _ReplaceAuthorizationPostProcessor();
      final chain = (HttpSecurity()
            ..setObjectPostProcessor(processor)
            ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
          .build();

      expect(chain.filters.whereType<AuthorizationFilter>(), hasLength(1));
      expect(chain.filters.whereType<AuthorizationFilter>().single, same(processor.replacement));
    });

    test('a processor returning an incompatible type is rejected', () {
      expect(
        () => (HttpSecurity()
              ..setObjectPostProcessor(_InvalidPostProcessor())
              ..authorizeHttpRequests((auth) => auth.anyRequest().permitAll()))
            .build(),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}

final class _NoopFilter extends SecurityFilter {
  @override
  int get order => 0;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) =>
      chain.next(request, response);
}

final class _TestAuthorizationFilter extends AuthorizationFilter {
  _TestAuthorizationFilter() : super();
}

final class _RecordingPostProcessor implements ObjectPostProcessor<Object> {
  final List<Object> processed = [];

  @override
  Object postProcess(Object object) {
    processed.add(object);
    return object;
  }
}

final class _ReplaceAuthorizationPostProcessor implements ObjectPostProcessor<Object> {
  AuthorizationFilter? replacement;

  @override
  Object postProcess(Object object) {
    if (object is AuthorizationFilter) {
      return replacement ??= _TestAuthorizationFilter();
    }
    return object;
  }
}

final class _InvalidPostProcessor implements ObjectPostProcessor<Object> {
  @override
  Object postProcess(Object object) => object is SecurityFilter ? 'not-a-filter' : object;
}
