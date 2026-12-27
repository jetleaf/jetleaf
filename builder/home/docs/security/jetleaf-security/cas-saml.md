---
title: CAS and SAML 2.0
description: Validating a CAS ticket and consuming a SAML assertion, and the parsers you must supply.
---

# CAS and SAML 2.0

CAS and SAML 2.0 are external authentication protocols: an identity lives at a
remote server and reaches your application as a ticket or a signed assertion.
`jetleaf_security` ships protocol adapters for both, not complete federation
products. The ticket and assertion plumbing, authority mapping and replay
checking are provided; the XML parsing and signature verification that only you
can choose are seams you fill.

This page is for application code that accepts one of those responses and for
anyone implementing the missing parser or validator. The token contracts they
produce are covered in
[Authentication, tokens and trust](./authentication-model.md).

## CAS

The Central Authentication Service (CAS) hands a browser a ticket and expects
your application to validate that ticket back-channel against the CAS server.
The adapter performs the HTTP exchange, parses the answer and turns it into a
`CasAssertion`.

### Protocol versions and ticket types

`CasProtocolVersion` has two values. `v2` uses the unprefixed endpoints;
`v3` uses the same operations under `p3/`. The response body is identical, so
the version only changes the path.

| Ticket | Validated by | Endpoint |
| --- | --- | --- |
| Service ticket (ST) | `validateServiceTicket` | `serviceValidate` |
| Proxy ticket (PT) | `validateProxyTicket` | `proxyValidate` |
| Proxy-granting ticket (PGT) | Passed as `proxyGrantingTicket` with a PT | `proxyValidate` |

A token is treated as a proxy request when its `targetService` is non-null.
`CasServiceTicketAuthenticationToken.isProxy()` reports that decision.

### CasTicketValidator

`CasTicketValidator` is the contract: `validateServiceTicket(ticket,
{serviceUrl})` and `validateProxyTicket(ticket, {targetService,
proxyGrantingTicket})`, both returning `Future<CasAssertion>`.
`DefaultCasTicketValidator` is the HTTP implementation. It sends a `GET` with `Accept: application/json` and rejects an
empty ticket with `BadCredentialsException`, a missing service URL with
`IllegalArgumentException`, and a non-2xx status, timeout or transport error
with `CasAuthenticationException`.

```dart title="lib/cas_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class CasConfiguration {
  @Pod()
  CasTicketValidator casTicketValidator() => DefaultCasTicketValidator(
        casServerUrlPrefix: Uri.parse('https://cas.example.com/cas'),
        serviceUrl: 'https://app.example.com/login',
        protocolVersion: CasProtocolVersion.v3,
      );

  @Pod()
  CasAuthenticationProvider casAuthenticationProvider(
    CasTicketValidator ticketValidator,
  ) =>
      CasAuthenticationProvider(
        ticketValidator: ticketValidator,
        authoritiesPopulator: const AttributeCasAuthoritiesPopulator(
          roleAttributes: ['memberOf', 'roles'],
        ),
      );
}
```

`DefaultCasTicketValidator` also accepts `responseParser`, `requestTimeout`
(default 30 seconds) and an `httpClient`, which is how you substitute a
transport in tests.

### Response parsers: JSON bundled, XML by you

`CasResponseParser.parse(String body)` returns a `CasAssertion`.
`JsonCasResponseParser` is bundled and is the default. It accepts both the
enveloped shape (`{"serviceResponse": {...}}`) and the flat shape
(`{"authenticationSuccess": {...}}`), normalizes each attribute value to a list
of strings, and throws `CasAuthenticationException` for a server failure or a
malformed body.

The CAS 2.0 and 3.0 protocols define an XML response, and this package has no
XML dependency. A server that only emits the XML `<cas:serviceResponse>`
document needs a `CasResponseParser` of yours, backed by an XML library. The gap
is deliberate: a regular expression over XML is not a safe parser.

The example below shows the shape of that parser. It is illustrative and does
not compile as written: the XML decoding is omitted, and `readElement` and
`readAttributes` are page-local helpers, not Jetleaf API.

```dart title="lib/xml_cas_response_parser.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

// Illustrative: supply readElement/readAttributes with an XML library.
@Component()
class XmlCasResponseParser implements CasResponseParser {
  const XmlCasResponseParser();

  @override
  CasAssertion parse(String body) {
    // Decode `body`, then read <cas:authenticationSuccess>.
    final user = readElement(body, 'cas:user');
    if (user == null || user.isEmpty) {
      throw CasAuthenticationException(
        'invalid_response',
        description: 'CAS success response has no user',
      );
    }
    return CasAssertion(
      principal: CasPrincipal(
        name: user,
        attributes: readAttributes(body),
      ),
    );
  }
}
```

Pass your parser to the validator with
`responseParser: const XmlCasResponseParser()`.

### CasAuthenticationProvider

`CasAuthenticationProvider` accepts `CasServiceTicketAuthenticationToken`s,
validates the service or proxy ticket through its `ticketValidator`, maps the
assertion through a `CasAuthoritiesPopulator` and returns an authenticated
token whose principal is the `CasPrincipal`.

`AttributeCasAuthoritiesPopulator` is the default populator. Every value of the
attributes named in `roleAttributes` (default `memberOf` and `roles`) becomes
`rolePrefix + value` (default prefix `ROLE_`).

```dart title="lib/cas_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class CasLogin {
  CasLogin(this._provider);

  final CasAuthenticationProvider _provider;

  Future<Authentication?> signIn({
    required String ticket,
    required String serviceUrl,
  }) =>
      _provider.authenticate(
        CasServiceTicketAuthenticationToken(
          ticket: ticket,
          serviceUrl: serviceUrl,
        ),
      );
}
```

The returned token carries the assertion and the mapped authorities. Call
`eraseCredentials()` on it once you no longer need the raw ticket.

## SAML 2.0

In SAML 2.0 the identity provider signs an assertion and posts it to your
assertion consumer service. Your application is the relying party: it decides
which identity providers it trusts, verifies the signature, checks audience and
time conditions, rejects replays, and maps attributes to authorities.

### Relying-party registration

`Saml2RelyingPartyRegistration` is the trust configuration for one identity
provider. It holds the service provider `entityId`, the
`assertionConsumerServiceUrl`, the expected `assertingPartyEntityId`, the
identity provider's signing certificates as PEM text, and the
`assertionValidityTolerance` (default two minutes). `wantAssertionsSigned` and
`wantResponseSigned` both default to `true`.

`Saml2RelyingPartyRegistrationRepository` looks registrations up by id or entity
id. `InMemorySaml2RelyingPartyRegistrationRepository` indexes a list of them by
both keys.

```dart title="lib/saml_registration_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

// The identity provider's signing certificate, loaded at startup.
const String idpCertificatePem = '-----BEGIN CERTIFICATE-----...';

@Configuration()
class SamlRegistrationConfiguration {
  @Pod()
  Saml2RelyingPartyRegistrationRepository saml2Registrations() =>
      InMemorySaml2RelyingPartyRegistrationRepository([
        Saml2RelyingPartyRegistration(
          registrationId: 'okta',
          entityId: 'https://app.example.com/saml/metadata',
          assertionConsumerServiceUrl:
              Uri.parse('https://app.example.com/saml/acs'),
          assertingPartyEntityId: 'http://www.okta.com/exk123',
          verificationCertificatePems: {idpCertificatePem},
        ),
      ]);
}
```

### Assertion and validator contracts

`Saml2Assertion` is the parsed, XML-free model: `id` (the replay key),
`issuer`, `nameId`, `audiences`, the time fields, `sessionIndex` and
`attributes`. `isValidAt(now, {clockSkew})` checks its window, treating an
absent bound as satisfied; `isForAudience(entityId)` and `valuesFor(name)` read
the audience set and attributes.

`Saml2AssertionValidator` is the XML-facing contract: `validate({required
String samlResponse, required Saml2RelyingPartyRegistration registration})`
returns a `Future<Saml2Assertion>`. An implementation must parse the response,
verify the XML signature against the registration certificates, and check the
status, issuer, audience, destination and time conditions. A rejection throws
`Saml2AuthenticationException`.

```dart title="lib/xml_saml2_assertion_validator.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

// Illustrative: XmlDsigVerifier is page-local, not Jetleaf API, and does the
// XML parsing and signature work. Supply a real XML-DSig implementation.
@Component()
class XmlSaml2AssertionValidator implements Saml2AssertionValidator {
  XmlSaml2AssertionValidator(this._verifier);

  final XmlDsigVerifier _verifier;

  @override
  Future<Saml2Assertion> validate({
    required String samlResponse,
    required Saml2RelyingPartyRegistration registration,
  }) async {
    final signed = _verifier.verify(samlResponse, registration);
    return Saml2Assertion(
      id: signed.id,
      issuer: signed.issuer,
      nameId: signed.nameId,
      audiences: signed.audiences,
      notBefore: signed.notBefore,
      notOnOrAfter: signed.notOnOrAfter,
      attributes: signed.attributes,
    );
  }
}
```

### Replay cache

A SAML assertion is a bearer credential until its `NotOnOrAfter`.
`Saml2ReplayCache` records accepted ids: `contains(assertionId)`,
`add(assertionId, expiresAt)` and `removeExpired()`. `InMemorySaml2ReplayCache`
is the default and is correct for a single isolate only. For several isolates,
instances or a restart between two uses of one assertion, implement the cache
over a shared store such as a database or cache server.

`Saml2AuthenticationProvider` rejects a replayed id with code `replay` and
records an accepted assertion until `notOnOrAfter`, or for one hour plus the
registration tolerance when the assertion states no expiry.

```dart title="lib/saml_replay_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class SamlReplayConfiguration {
  @Pod()
  Saml2ReplayCache saml2ReplayCache() => InMemorySaml2ReplayCache();
}
```

### Authorities mapper

`Saml2AuthoritiesMapper.map(Saml2Assertion)` returns the authorities for a
validated assertion. `AttributeSaml2AuthoritiesMapper` is the default: every
value of `roleAttributes` (default `memberOf`, `roles` and `Role`) becomes
`rolePrefix + value` (default `ROLE_`).

```dart title="lib/saml_authorities_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class SamlAuthoritiesConfiguration {
  @Pod()
  Saml2AuthoritiesMapper saml2AuthoritiesMapper() =>
      const AttributeSaml2AuthoritiesMapper(
        roleAttributes: ['groups', 'roles'],
      );
}
```

Wiring the provider and consuming it from a service:

```dart title="lib/saml_authentication_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';

@Configuration()
class SamlAuthenticationConfiguration {
  @Pod()
  Saml2AuthenticationProvider saml2AuthenticationProvider(
    Saml2AssertionValidator validator,
    Saml2RelyingPartyRegistrationRepository registrations,
    Saml2ReplayCache replayCache,
    Saml2AuthoritiesMapper authoritiesMapper,
  ) =>
      Saml2AuthenticationProvider(
        validator: validator,
        registrations: registrations,
        replayCache: replayCache,
        authoritiesMapper: authoritiesMapper,
      );
}
```

```dart title="lib/saml_login.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

@Service()
class SamlLogin {
  SamlLogin(this._provider);

  final Saml2AuthenticationProvider _provider;

  Future<Authentication> signIn({
    required String samlResponse,
    required String registrationId,
  }) async {
    final result = await _provider.authenticate(
      Saml2AuthenticationToken(
        samlResponse: samlResponse,
        registrationId: registrationId,
      ),
    );
    if (result == null) {
      throw Saml2AuthenticationException('invalid_response');
    }
    return result;
  }
}
```

After the validator returns, the provider rejects an assertion whose non-empty
audience set lacks the registration `entityId` (`audience_mismatch`), one
outside its time window (`invalid_assertion`), and a replayed id (`replay`). It
also rejects an empty response (`invalid_response`) and an unknown registration
(`registration_not_found`).

### The missing XML-DSig default

There is no default `Saml2AssertionValidator`. Verifying a SAML signature
correctly means XML canonicalization and the registered XML-DSig algorithms, and
parsing XML safely needs a real XML parser rather than a regular expression.
Hand-rolling either would be insecure, so the package leaves the whole
XML-facing step to you and keeps the rest of the flow, replay detection,
authority mapping and token creation, unchanged. Supply a validator backed by an
XML and XML-DSig library.

## What an application must provide

| Need | CAS | SAML 2.0 |
| --- | --- | --- |
| XML parsing | Only when the server answers XML (a parser of yours) | Yes, inside your validator |
| Signature verification | Handled by the CAS back channel, not this adapter | Yes, XML-DSig against the registration certificates |
| Authority policy | Optional `CasAuthoritiesPopulator` | Optional `Saml2AuthoritiesMapper` |
| Replay store | Not part of the adapter | Shared `Saml2ReplayCache` for multiple isolates |

Both adapters validate a protocol message and produce a trusted token. They do
not discover identity providers, fetch metadata or manage single logout. For
the surrounding pipeline, see
[Authentication managers and providers](./managers-and-providers.md) and, for
writing your own provider, [Custom authentication](./custom-authentication.md).
