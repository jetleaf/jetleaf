import 'dart:convert';

import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:test/test.dart';

import '../helpers/mock_http.dart';

const String _pem = '''
-----BEGIN CERTIFICATE-----
MIIEDzCCAvegAwIBAgIUcpVciGKuEkJD2IJlP1cPA0WQ/Q4wDQYJKoZIhvcNAQEL
BQAwgZYxCzAJBgNVBAYTAlVTMRMwEQYDVQQIDApDYWxpZm9ybmlhMRYwFAYDVQQH
DA1TYW4gRnJhbmNpc2NvMRIwEAYDVQQKDAlBY21lIENvcnAxEzARBgNVBAsMCk9w
ZXJhdGlvbnMxFDASBgNVBAsMC0VuZ2luZWVyaW5nMRswGQYDVQQDDBJhbGljZUBh
Y21lLmV4YW1wbGUwHhcNMjYxMjIzMTI0NDM4WhcNMzYxMjIwMTI0NDM4WjCBljEL
MAkGA1UEBhMCVVMxEzARBgNVBAgMCkNhbGlmb3JuaWExFjAUBgNVBAcMDVNhbiBG
cmFuY2lzY28xEjAQBgNVBAoMCUFjbWUgQ29ycDETMBEGA1UECwwKT3BlcmF0aW9u
czEUMBIGA1UECwwLRW5naW5lZXJpbmcxGzAZBgNVBAMMEmFsaWNlQGFjbWUuZXhh
bXBsZTCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAMrQCAdeQIfpytK2
0Z944VUnCo+CcG+0weZwJuLwKVJIEUOrHWExrdS6DfcsH+4YEiwDhZIauf0iOh8Y
AmeOBmb5rqa/rsgfUNIrUfY0ozjiz4sKXand1GVn7mgK0YdhUr6cGOg1v91qYvqq
nUY8+xcXLChbUEK61/IxmQptEz6RLh3S7rCvIVX36dwcpREY5AP1vkeQYQbN1Qby
k8vEDySM/aticPd9vbf9L80JKd7/uJBZxhGCrn8ZGt68L4jLRWFzlCKvn42BoeiQ
JQy2D+8fP+rsHx9sySa+UK3FzwaGRW921NcVXSS7LJzzHwYJ1yQUKYycUtMldHv6
XjrcPJUCAwEAAaNTMFEwHQYDVR0OBBYEFNhixzF1wTUoiC366/sVeBpDWrGAMB8G
A1UdIwQYMBaAFNhixzF1wTUoiC366/sVeBpDWrGAMA8GA1UdEwEB/wQFMAMBAf8w
DQYJKoZIhvcNAQELBQADggEBAIxqIxAeUYVoKTt44I8xCNbc7gau0UzNa3Sj9Q4o
+cJk/Jrmecg6D7m6ZuRTDolAFYtVmgFPVAzP1tgFT1cSniKmYgmjxncVQIc9fagL
hsAeUUsjyVtXTkWJ1eXLRCk+fHbVO8+7OgfsC+hvvdr83tdAy9AEOkR8QvEO1Hji
7ALmR77YUJ+l8FnjcifOoZqLAgSUmB52kKqOM+X2lG5b5EhTJYvA1oyNo6mgMd++
3x5L1AJ9Od4r3YyS88/XtaMUVJ3bAXzaqpQSgT/foFlKC9fxOCfsuXg/2y/fTPvR
U0VyNy7cnMqb1lJbXKvRoBeutl2XpMSEttUGI6IPCW5qgD0=
-----END CERTIFICATE-----
''';

X509Certificate _certificate({
  required DateTime notBefore,
  required DateTime notAfter,
  String commonName = 'alice',
  List<String> organizationalUnits = const ['Operations'],
}) {
  return X509Certificate(
    der: const [0x30, 0x00],
    subject: X509DistinguishedName([
      const X509NameAttribute(X509ObjectIdentifiers.country, 'US'),
      for (final unit in organizationalUnits)
        X509NameAttribute(X509ObjectIdentifiers.organizationalUnit, unit),
      X509NameAttribute(X509ObjectIdentifiers.commonName, commonName),
    ]),
    issuer: X509DistinguishedName([
      const X509NameAttribute(X509ObjectIdentifiers.commonName, 'ca'),
    ]),
    serialNumber: '01',
    notBefore: notBefore,
    notAfter: notAfter,
  );
}

void main() {
  const decoder = Asn1X509CertificateDecoder();
  final now = DateTime.utc(2026, 12, 23, 12);

  group('Asn1X509CertificateDecoder', () {
    test('parses a PEM certificate into subject, issuer and validity', () {
      final certificate = decoder.decodePem(_pem);

      expect(certificate.subject.commonName, 'alice@acme.example');
      expect(certificate.subject.organization, 'Acme Corp');
      expect(certificate.subject.organizationalUnits, [
        'Operations',
        'Engineering',
      ]);
      expect(certificate.subject.country, 'US');
      expect(certificate.issuer.commonName, 'alice@acme.example');
      expect(certificate.serialNumber, isNotEmpty);
      expect(certificate.notBefore.isUtc, isTrue);
      expect(certificate.notAfter.isAfter(certificate.notBefore), isTrue);
      expect(certificate.der, isNotEmpty);
    });

    test('decodes base64 DER and raw DER to the same certificate', () {
      final fromPem = decoder.decodePem(_pem);
      final base64Body = _pem
          .split('-----')
          .firstWhere(
            (part) => part.trim().isNotEmpty && !part.contains('CERTIFICATE'),
          )
          .replaceAll(RegExp(r'\s'), '');

      final fromText = decoder.decode(base64Body);
      final fromDer = decoder.decodeDer(base64.decode(base64Body));

      expect(fromText, fromPem);
      expect(fromDer, fromPem);
    });

    test('rejects text that is neither PEM nor base64', () {
      expect(
        () => decoder.decode('not a certificate'),
        throwsA(isA<X509CertificateException>()),
      );
    });

    test('rejects a PEM document without a certificate block', () {
      expect(
        () => decoder.decodePem(
          '-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----',
        ),
        throwsA(isA<X509CertificateException>()),
      );
    });

    test('rejects truncated DER', () {
      expect(
        () => decoder.decodeDer(const [0x30, 0x82, 0x01, 0x00]),
        throwsA(isA<X509CertificateException>()),
      );
    });
  });

  group('X509Certificate validity', () {
    test('reports the closed window', () {
      final certificate = _certificate(
        notBefore: DateTime.utc(2026, 1, 1),
        notAfter: DateTime.utc(2026, 12, 31),
      );

      expect(certificate.isValidAt(DateTime.utc(2026, 6, 1)), isTrue);
      expect(certificate.isValidAt(DateTime.utc(2025, 12, 31)), isFalse);
      expect(certificate.isValidAt(DateTime.utc(2027, 1, 1)), isFalse);
      expect(certificate.isExpiredAt(DateTime.utc(2027, 1, 1)), isTrue);
      expect(certificate.isNotYetValidAt(DateTime.utc(2025, 12, 31)), isTrue);
    });
  });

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

  group('X509AuthenticationProvider', () {
    test('maps authorities and returns a verified token', () async {
      final certificate = _certificate(
        notBefore: DateTime.utc(2026, 1, 1),
        notAfter: DateTime.utc(2027, 1, 1),
      );
      final provider = X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        clock: () => now,
      );

      final result = await provider.authenticate(
        X509AuthenticationToken.unauthenticated(certificate),
      );

      expect(result, isA<X509AuthenticationToken>());
      expect(result!.isAuthenticated, isTrue);
      expect(result.name, 'alice');
      expect(
        result.authorities.map((authority) => authority.authority),
        containsAll(['ROLE_Operations']),
      );
    });

    test('rejects an expired certificate', () async {
      final certificate = _certificate(
        notBefore: DateTime.utc(2025, 1, 1),
        notAfter: DateTime.utc(2026, 1, 1),
      );
      final provider = X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        clock: () => now,
      );

      await expectLater(
        provider.authenticate(
          X509AuthenticationToken.unauthenticated(certificate),
        ),
        throwsA(isA<CredentialsExpiredException>()),
      );
    });

    test('rejects a certificate that is not valid yet', () async {
      final certificate = _certificate(
        notBefore: DateTime.utc(2027, 1, 1),
        notAfter: DateTime.utc(2028, 1, 1),
      );
      final provider = X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        clock: () => now,
      );

      await expectLater(
        provider.authenticate(
          X509AuthenticationToken.unauthenticated(certificate),
        ),
        throwsA(isA<CredentialsExpiredException>()),
      );
    });

    test('rejects a certificate reported revoked', () async {
      final certificate = _certificate(
        notBefore: DateTime.utc(2026, 1, 1),
        notAfter: DateTime.utc(2027, 1, 1),
      );
      final provider = X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        revocationChecker: _RevokedChecker(),
        clock: () => now,
      );

      await expectLater(
        provider.authenticate(
          X509AuthenticationToken.unauthenticated(certificate),
        ),
        throwsA(isA<CredentialsExpiredException>()),
      );
    });

    test('returns null for an unsupported token', () async {
      final provider = X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
      );

      expect(
        await provider.authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'alice',
            credentials: 'x',
          ),
        ),
        isNull,
      );
    });

    test('honours clock skew at the window edges', () async {
      final certificate = _certificate(
        notBefore: DateTime.utc(2026, 12, 23, 12, 1),
        notAfter: DateTime.utc(2026, 12, 23, 13),
      );
      final provider = X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        clock: () => now,
        clockSkew: const Duration(minutes: 2),
      );

      expect(
        await provider.authenticate(
          X509AuthenticationToken.unauthenticated(certificate),
        ),
        isNotNull,
      );
    });
  });
}

class _RevokedChecker implements X509RevocationChecker {
  @override
  Future<bool> isRevoked(X509Certificate certificate) async => true;
}
