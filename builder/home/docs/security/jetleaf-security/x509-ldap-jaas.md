---
title: Certificate, directory and JAAS authentication
description: X.509 client certificates, LDAP binds and JAAS login modules, with their real limits.
---

# Certificate, directory and JAAS authentication

Jetleaf ships three authentication providers for credentials that come from
infrastructure rather than an application password store: X.509 client
certificates, LDAP directory binds and a JAAS-style stack of login modules.
This page is for you when you already run a certificate authority, a directory
server or a pluggable login pipeline, and you need to know what each provider
checks and what it leaves to you.

All three plug into the same `AuthenticationProvider` contract described in
[Authentication managers and providers](./managers-and-providers.md), and their
tokens follow the trust rules in
[Authentication, tokens and trust](./authentication-model.md).

## X.509

X.509 authentication derives an identity from a client certificate. The work
is split across several types: an extractor obtains the certificate text from
the request, a decoder parses it, a provider checks its validity window and
revocation, an authority mapper decides its roles, and a revocation checker is
the pluggable seam for the one check a certificate cannot answer by itself.

`X509Certificate` describes a certificate; it does not verify one. Chain
building, signature checks, name constraints and revocation are deliberately
outside it, so read the sections below as a description of policy, not of
cryptographic proof.

### Extracting a certificate

The HTTP extractor lives in `jetleaf_web_security`, not in
`jetleaf_security`. `ClientCertificateExtractor` returns the certificate text
for a `ServerHttpRequest`, or `null` when the request carries none.
`HeaderClientCertificateExtractor` reads a configurable header and defaults to
`X-Client-Cert`; `StaticClientCertificateExtractor` returns one fixed value and
exists for transports that expose the certificate outside the request object,
and for tests.

```dart title="lib/security/client_certificate_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web_security/authentication.dart';

@Configuration()
class ClientCertificateConfiguration {
  @Pod()
  ClientCertificateExtractor clientCertificateExtractor() =>
      const HeaderClientCertificateExtractor(headerName: 'X-Client-Cert');
}
```

The extractor returns the text unchanged. Decoding is the decoder's job, so
one extractor works with PEM and with base64 DER.

:::warning
A forwarded header is only as trustworthy as the proxy that sets it. If
clients can reach your application directly, they can send `X-Client-Cert`
themselves. Terminate TLS in front of the application and strip any
client-supplied copy of the header before trusting it.
:::

### Decoding and the validity window

`X509CertificateDecoder` turns certificate material into an `X509Certificate`.
The default `Asn1X509CertificateDecoder` accepts a PEM block, a DER blob or a
base64-encoded DER certificate through `decode`, plus the explicit `decodePem`
and `decodeDer` methods. Malformed input throws `X509CertificateException`
rather than returning `null`.

The decoder reads the serial number, issuer, validity and subject. It
normalizes times to UTC, rejects a certificate whose `notAfter` is before its
`notBefore`, and keeps extensions as opaque ASN.1: subject alternative names,
key usage, extended key usage and basic constraints are not interpreted. A
name that uses a string type the ASN.1 library cannot parse is rejected.

`X509Certificate` exposes the validity window as `notBefore` and `notAfter` and
answers three questions about it: `isValidAt` for the closed interval,
`isExpiredAt` for a time after the end, and `isNotYetValidAt` for a time before
the start.

```dart title="lib/security/client_certificate_inspector.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class ClientCertificateInspector {
  ClientCertificateInspector(this._decoder);

  final X509CertificateDecoder _decoder;

  X509Certificate inspect(String certificateText) {
    final certificate = _decoder.decode(certificateText);
    final now = DateTime.now().toUtc();
    if (certificate.isNotYetValidAt(now) || certificate.isExpiredAt(now)) {
      throw X509CertificateException(
        'Certificate is not valid at $now: '
        '${certificate.notBefore.toIso8601String()} to '
        '${certificate.notAfter.toIso8601String()}',
      );
    }
    return certificate;
  }
}
```

Register the decoder so the inspector can receive it:

```dart title="lib/security/x509_decoder_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class X509DecoderConfiguration {
  @Pod()
  X509CertificateDecoder x509CertificateDecoder() =>
      const Asn1X509CertificateDecoder();
}
```

The provider applies the same window with a tolerance. `X509AuthenticationProvider`
takes a `clockSkew` (zero by default) and rejects a certificate that is not yet
valid or already expired with `CredentialsExpiredException`.

### Authority mapping

`X509AuthorityMapper` turns a validated certificate into a set of
`GrantedAuthority` values. The default `SubjectAttributeX509AuthorityMapper`
reads one subject attribute, organizational unit by default, and prefixes each
value with `ROLE_`, so `OU=Operations` becomes `ROLE_Operations`. Values are
trimmed, blank values are skipped and duplicates collapse into a set. An empty
result is valid: it means authenticated but unprivileged.

Supply your own mapper when roles live somewhere else, such as an email domain
or a custom attribute.

```dart title="lib/security/organizational_unit_authority_mapper.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Component()
class OrganizationalUnitAuthorityMapper implements X509AuthorityMapper {
  const OrganizationalUnitAuthorityMapper();

  @override
  Set<GrantedAuthority> map(X509Certificate certificate) {
    final units = certificate.subject.obtainOrganizationalUnits();
    return {
      for (final unit in units)
        if (unit.trim().isNotEmpty)
          SimpleGrantedAuthority('ROLE_${unit.trim()}'),
    };
  }
}
```

The mapper runs only after the date and revocation checks pass. It must not
retain the certificate beyond the call.

### Revocation

Revocation is the one validity check a certificate cannot answer by itself: it
needs a CRL, an OCSP responder or a deployment-specific deny list, and the
security package ships no such source. `X509RevocationChecker` is the seam, and
`NoOpX509RevocationChecker` is the default. The no-op checker reports every
certificate as valid, so a revoked but unexpired certificate is accepted when
you leave it in place.

An implementation returns `true` only when revocation is positively
established, and must throw on a transport failure instead of returning
`false`, so an unreachable responder never looks like "not revoked".

```dart title="lib/security/revocation_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

// Not part of Jetleaf: your own revocation source.
typedef RevocationLookup = Future<bool> Function(String serialNumber);

// Not part of Jetleaf: adapts a lookup to the revocation seam.
final class LookupX509RevocationChecker implements X509RevocationChecker {
  const LookupX509RevocationChecker(this._lookup);

  final RevocationLookup _lookup;

  @override
  Future<bool> isRevoked(X509Certificate certificate) =>
      _lookup(certificate.serialNumber);
}

@Configuration()
class RevocationConfiguration {
  @Pod()
  X509RevocationChecker x509RevocationChecker() {
    final revoked = <String>{'1A2B3C'};
    return LookupX509RevocationChecker(
      (serial) async => revoked.contains(serial),
    );
  }

  @Pod()
  X509AuthenticationProvider x509AuthenticationProvider(
    X509RevocationChecker revocationChecker,
  ) =>
      X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        revocationChecker: revocationChecker,
        clockSkew: const Duration(minutes: 1),
      );
}
```

The provider preserves the certificate in the returned token and chooses the
principal from the subject common name, falling back to the rendered subject.
It does not decode certificates, so the token must be built from an already
decoded `X509Certificate`.

## LDAP

LDAP authentication verifies a username and password by binding to a directory
server. The flow is: open a connection, optionally bind as a manager, search for
the user's entry, bind as that entry with the supplied password, map the entry
to `UserDetails`, and run account-status checks. The connection is closed in a
`finally` block.

### Connection and LDAPS

`LdapConnectionFactory` opens connections. The `dart:io` implementation,
`SocketLdapConnectionFactory`, takes a host, a port (389 by default), a
`useTls` flag, a connect and read timeout (30 seconds by default) and an
optional `SecurityContext`.

With `useTls: true` it connects with `SecureSocket` from the first byte. That
is LDAPS, normally on port 636. It is not StartTLS: there is no plaintext
connect followed by an upgrade, and no way to negotiate TLS on an existing
connection.

```dart title="lib/security/directory_configuration.dart"
import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class DirectoryConfiguration {
  @Pod()
  SocketLdapConnectionFactory ldapConnectionFactory() =>
      SocketLdapConnectionFactory(
        host: 'ldap.example.com',
        port: 636,
        useTls: true,
        securityContext: SecurityContext(withTrustedRoots: true),
        timeout: const Duration(seconds: 10),
      );
}
```

Without a `SecurityContext`, the system trust store is used. Each `connect`
call opens a fresh connection; the factory keeps no pool.

### Simple bind

`LdapConnection.bind` sends an LDAP v3 simple bind: the distinguished name and
the password. An empty DN and password perform an anonymous bind, which some
servers allow. A rejected bind throws `LdapBindException` carrying the server's
result code and optional diagnostic text.

`LdapAuthenticationProvider` performs two binds when a manager is configured:
one as the manager for the search, then one as the user entry with the supplied
password. Without a manager DN the search is anonymous. A rejected user bind
becomes `BadCredentialsException`, and an empty password is rejected before any
connection is opened.

```dart title="lib/security/directory_login_service.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class DirectoryLoginService {
  DirectoryLoginService(this._manager);

  final AuthenticationManager _manager;

  Future<Authentication> signIn(String username, String password) =>
      _manager.authenticate(
        LdapAuthenticationToken.unauthenticated(
          username: username,
          password: password,
        ),
      );
}
```

:::caution
A simple bind sends the password in clear text over a plain socket. Use
`useTls: true`, or terminate TLS in a way the connection actually uses, before
you send real credentials.
:::

### Search and filters

A bind needs the entry's distinguished name, which is usually not the login
name, so the provider searches first. `LdapUserSearch` is the seam;
`FilterLdapUserSearch` is the default. It builds
`(&(<uidAttribute>=<escaped username>)(<extra filter>))`, runs a subtree search
from `baseDn` by default, and requests a configured attribute list.

```dart title="lib/security/ldap_user_search_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class LdapUserSearchConfiguration {
  @Pod()
  FilterLdapUserSearch ldapUserSearch() => FilterLdapUserSearch(
        baseDn: 'ou=people,dc=example,dc=com',
        uidAttribute: 'uid',
        attributes: const ['uid', 'cn', 'memberOf'],
        filter: LdapAndFilter([
          const LdapPresenceFilter('mail'),
          LdapNotFilter(
            const LdapEqualityFilter('accountStatus', 'disabled'),
          ),
        ]),
        scope: LdapSearchScope.wholeSubtree,
      );

  @Pod()
  LdapAuthenticationProvider ldapAuthenticationProvider(
    SocketLdapConnectionFactory connectionFactory,
    FilterLdapUserSearch userSearch,
  ) =>
      LdapAuthenticationProvider(
        connectionFactory: connectionFactory,
        userSearch: userSearch,
      );
}
```

Filters are a small tree: `LdapEqualityFilter` and `LdapPresenceFilter` are the
leaves, and `LdapAndFilter`, `LdapOrFilter` and `LdapNotFilter` combine them.
Escape any value that comes from a user with `LdapFilter.escapeValue` before it
enters an equality filter; the default search does that for the login name.

`AttributeLdapUserDetailsMapper` reads the username from `uid` and turns every value of each `memberOf` attribute into `ROLE_<value>`. Group values are used verbatim, so a DN-valued `memberOf` becomes a role containing the whole DN. Supply a different `LdapUserDetailsMapper` when your directory stores group names inside DNs.

### The BER codec

LDAP messages are BER-encoded. `LdapBerWriter` builds requests and
`LdapBerReader` decodes replies into `LdapBerElement` values. The reader accepts
definite lengths only, with at most four length octets, and `frameLength`
returns how many bytes a complete message needs so a stream transport can
accumulate them. `MAX_FRAME_LENGTH` caps a frame at 16 MiB, so a hostile peer
cannot make the client allocate without bound from a four-byte header.

```dart title="lib/security/ldap_filter_codec.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

@Service()
class LdapFilterCodec {
  List<int> encode(LdapFilter filter) {
    final writer = LdapBerWriter();
    filter.writeTo(writer);
    return writer.toBytes();
  }

  LdapBerElement decode(List<int> message) =>
      LdapBerReader(message).readElement();

  int? frameLength(List<int> buffer) =>
      LdapBerReader.frameLength(buffer);
}
```

A presence filter encodes as the primitive context tag `[7]`, so a decoded
`(objectClass=*)` element has tag `0x87`. The writer uses minimal two's
complement for integers and minimal long-form lengths, and every method
appends rather than overwrites.

### What is not supported

- **StartTLS.** Only plain sockets and LDAPS through `useTls`.
- **SASL binds.** `bind` implements simple authentication only.
- **Controls and paged results.** Searches send no controls, so a large
  result set is limited only by the server's size limit.
- **Referrals.** Search responses of type `searchResRef` are skipped.
- **Alias dereferencing.** Searches always send "never dereference aliases".
- **Binary attribute values.** Values are decoded as UTF-8 with replacement,
  which suits directory text but loses binary data.
- **Connection pooling and concurrency.** One connection runs one operation at
  a time; use one per request or serialize calls.

## JAAS

JAAS is the Java Authentication and Authorization Service. In Java a
`LoginContext` drives ordered `LoginModule`s over a mutable `Subject` through
`login`, `commit` and `abort` phases. Dart has no `Subject`, and Jetleaf's
`AuthenticationProvider` already models the useful part: verify a token and
return a trusted token or fail. The adapter therefore does not recreate the
Java lifecycle; it keeps the control-flag semantics of a module stack.

### Login module and control flags

`JaasLoginModule` pairs an `AuthenticationProvider` with a `JaasControlFlag`,
and `JaasAuthenticationProvider` runs the stack in order.

| Flag | On success | On failure |
| --- | --- | --- |
| `required` | Supplies the result if none exists | Login fails at the end; later modules still run |
| `requisite` | Supplies the result if none exists | Stops the stack and throws immediately |
| `sufficient` | Supplies the result if none exists | Ignored, unless a later required or requisite module fails |
| `optional` | Supplies the result only when none exists | Ignored |

Two consequences are easy to miss. A `sufficient` success does not survive a
later `required` or `requisite` failure. And the stack returns one token: it
does not merge principals or authorities from several successful modules.

```dart title="lib/security/login_module_configuration.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class LoginModuleConfiguration {
  @Pod()
  JaasAuthenticationProvider jaasAuthenticationProvider(
    X509AuthenticationProvider certificates,
    LdapAuthenticationProvider directory,
  ) =>
      JaasAuthenticationProvider([
        JaasLoginModule(certificates, JaasControlFlag.optional),
        JaasLoginModule(directory, JaasControlFlag.required),
      ]);
}
```

With this stack, a username and password token is declined by the certificate
module and handled by the directory module. A client-certificate token can add
a result from the certificate module, but the required directory module still
gates the login.

### The provider

`JaasAuthenticationProvider.supports` is true when any module's provider
supports the token. During `authenticate`:

- A `requisite` failure stops the stack and rethrows.
- A `required` failure is remembered, later modules still run, and the login
  fails at the end.
- A `sufficient` success supplies the result unless a required or requisite
  module later fails.
- An `optional` success supplies a result only when none exists.
- When every module declines or fails, the first failure is rethrown, or
  `BadCredentialsException` when nothing failed explicitly.
- An empty module list throws `IllegalArgumentException`.

A complete application only needs a starter and an entry point around these
pods:

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

@JetleafApplicationStarter()
class DirectoryApplication {}

Future<void> main(List<String> args) async {
  await JetleafApplication.run(DirectoryApplication(), args);
}
```

## Choosing between them

| You have | Use | Because |
| --- | --- | --- |
| A CA and client certificates terminated at TLS | X.509 | Identity arrives with the connection, and the provider only has to check dates, revocation and roles |
| Users and groups in a directory | LDAP | The bind proves the password and the entry supplies the user details |
| Several mechanisms that must be combined or prioritized | JAAS | Control flags express which module gates the login |
| Credentials in your own store | `DaoAuthenticationProvider` | Covered in [Authentication managers and providers](./managers-and-providers.md) |

The X.509 provider trusts whatever certificate bytes it receives. It performs
no signature or chain validation, so the transport that extracted the
certificate is the real trust boundary; [Transport security](../../concepts/transport-security.md)
covers that layer. The LDAP provider authenticates one directory entry per
connection and has no StartTLS or SASL path, so pick LDAPS when the network is
not trusted. The JAAS stack composes either of them without adding validation
of its own.

For the failure types these providers throw, see
[Security exceptions](./exceptions.md); for the user model behind the LDAP
mapping, see [Users and authorities](./users-and-authorities.md).
