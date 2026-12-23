import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;

import '../../core/shared/exceptions.dart';
import './cas_assertion.dart';
import './cas_exception.dart';
import './cas_response_parser.dart';

/// {@template cas_protocol_version}
/// Which CAS validation endpoint a [DefaultCasTicketValidator] talks to.
///
/// CAS 2.0 serves `serviceValidate` and `proxyValidate`; CAS 3.0 serves the
/// same operations under `p3/`. The response body is identical for the two
/// versions, so only the path changes.
/// {@endtemplate}
enum CasProtocolVersion {
  /// CAS 2.0 endpoints without the `p3` prefix.
  v2,

  /// CAS 3.0 endpoints under `p3/`.
  v3,
}

/// {@template cas_ticket_validator}
/// Validates CAS service and proxy tickets against a CAS server.
///
/// A service ticket proves that a user authenticated at the CAS server for a
/// particular service URL. The validator performs the back-channel call and
/// returns the [CasAssertion]; it does not create a Jetleaf authentication.
///
/// ### Contract and invariants
/// - An empty ticket throws [BadCredentialsException].
/// - A missing service URL throws [IllegalArgumentException].
/// - A server failure throws [CasAuthenticationException].
/// - Network and timeout failures are translated, never leaked.
///
/// ### See Also
/// - [DefaultCasTicketValidator] — the HTTP implementation.
/// {@endtemplate}
abstract interface class CasTicketValidator {
  /// {@template cas_ticket_validator.validate_service_ticket}
  /// Validates a service ticket.
  ///
  /// ### Parameters
  /// - [ticket] — the `ticket` query parameter received from the CAS server.
  /// - [serviceUrl] — the service URL the ticket was issued for; defaults to
  ///   the validator's configured URL.
  ///
  /// ### Returns
  /// The validated assertion.
  ///
  /// ### Throws
  /// [BadCredentialsException] for an empty ticket,
  /// [IllegalArgumentException] for a missing service URL, and
  /// [CasAuthenticationException] for a rejected or unreadable response.
  /// {@endtemplate}
  Future<CasAssertion> validateServiceTicket(
    String ticket, {
    String? serviceUrl,
  });

  /// {@template cas_ticket_validator.validate_proxy_ticket}
  /// Validates a proxy ticket for a target service.
  ///
  /// ### Parameters
  /// - [ticket] — the proxy ticket.
  /// - [targetService] — the service the proxy ticket was issued for.
  /// - [proxyGrantingTicket] — the proxy-granting ticket, when the flow uses
  ///   one.
  ///
  /// ### Returns
  /// The validated assertion.
  ///
  /// ### Throws
  /// [BadCredentialsException] for an empty ticket,
  /// [IllegalArgumentException] for an empty target service, and
  /// [CasAuthenticationException] for a rejected or unreadable response.
  /// {@endtemplate}
  Future<CasAssertion> validateProxyTicket(
    String ticket, {
    required String targetService,
    String? proxyGrantingTicket,
  });
}

/// {@template default_cas_ticket_validator}
/// [CasTicketValidator] that calls a CAS server over HTTP.
///
/// Parameters are sent as a query string on a `GET` to
/// `casServerUrlPrefix/serviceValidate` (or `p3/serviceValidate`), with
/// `Accept: application/json`. The response body is handed to
/// [responseParser], which decides how a CAS answer is represented.
///
/// ### Contract and invariants
/// - The client is injectable; the default is a new [http.Client].
/// - A non-2xx status throws [CasAuthenticationException] without parsing the
///   body.
/// - A timeout throws [CasAuthenticationException] with code `timeout`.
/// - Transport errors throw [CasAuthenticationException] with code
///   `network_error`.
///
/// ### Example
/// ```dart
/// final validator = DefaultCasTicketValidator(
///   casServerUrlPrefix: Uri.parse('https://cas.example.com/cas'),
///   serviceUrl: 'https://app.example.com/login',
/// );
/// final assertion = await validator.validateServiceTicket(ticket);
/// ```
///
/// ### See Also
/// - [CasTicketValidator] — the contract.
/// - [JsonCasResponseParser] — the default body parser.
/// {@endtemplate}
final class DefaultCasTicketValidator implements CasTicketValidator {
  /// Base URL of the CAS server, without a trailing validation path.
  final Uri casServerUrlPrefix;

  /// Default service URL used when a call does not supply one.
  final String? serviceUrl;

  /// Protocol version selecting the endpoint path.
  final CasProtocolVersion protocolVersion;

  /// Body parser; defaults to [JsonCasResponseParser].
  final CasResponseParser responseParser;

  /// Request timeout; defaults to 30 seconds.
  final Duration requestTimeout;

  final http.Client _httpClient;

  /// {@macro default_cas_ticket_validator}
  ///
  /// ### Parameters
  /// - [casServerUrlPrefix] and [serviceUrl] — endpoint identity; the service
  ///   URL may also be passed per call.
  /// - [protocolVersion] — CAS 2.0 or 3.0 paths; defaults to
  ///   [CasProtocolVersion.v2].
  /// - [responseParser] — body parser; defaults to [JsonCasResponseParser].
  /// - [requestTimeout] — HTTP timeout; defaults to 30 seconds.
  /// - [httpClient] — transport; defaults to a new [http.Client].
  DefaultCasTicketValidator({
    required this.casServerUrlPrefix,
    this.serviceUrl,
    this.protocolVersion = CasProtocolVersion.v2,
    CasResponseParser? responseParser,
    this.requestTimeout = const Duration(seconds: 30),
    http.Client? httpClient,
  }) : responseParser = responseParser ?? const JsonCasResponseParser(),
       _httpClient = httpClient ?? http.Client();

  @override
  Future<CasAssertion> validateServiceTicket(
    String ticket, {
    String? serviceUrl,
  }) {
    final service = _requireService(serviceUrl ?? this.serviceUrl);
    return _validate(_endpoint('serviceValidate'), {
      'ticket': _requireTicket(ticket),
      'service': service,
    });
  }

  @override
  Future<CasAssertion> validateProxyTicket(
    String ticket, {
    required String targetService,
    String? proxyGrantingTicket,
  }) {
    if (targetService.isEmpty) {
      throw IllegalArgumentException('targetService must not be empty');
    }
    final parameters = <String, String>{
      'ticket': _requireTicket(ticket),
      'targetService': targetService,
      'pgt': ?proxyGrantingTicket,
    };
    return _validate(_endpoint('proxyValidate'), parameters);
  }

  /// Joins the configured base URL with a validation path.
  Uri _endpoint(String operation) {
    final prefix = protocolVersion == CasProtocolVersion.v3 ? 'p3/' : '';
    final base = casServerUrlPrefix.toString().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base/$prefix$operation');
  }

  /// Performs one HTTP exchange and parses the answer.
  Future<CasAssertion> _validate(
    Uri endpoint,
    Map<String, String> parameters,
  ) async {
    final uri = endpoint.replace(queryParameters: parameters);
    final http.Response response;
    try {
      response = await _httpClient
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(requestTimeout);
    } on TimeoutException catch (error) {
      throw CasAuthenticationException(
        'timeout',
        description: 'CAS validation request timed out',
        cause: error,
      );
    } on Object catch (error) {
      throw CasAuthenticationException(
        'network_error',
        description: 'CAS validation request failed',
        cause: error,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CasAuthenticationException(
        'invalid_response',
        description: 'CAS server returned status ${response.statusCode}',
      );
    }
    return responseParser.parse(response.body);
  }

  /// Rejects an empty service URL.
  static String _requireService(String? service) {
    if (service == null || service.isEmpty) {
      throw IllegalArgumentException('serviceUrl is required');
    }
    return service;
  }

  /// Rejects an empty ticket.
  static String _requireTicket(String ticket) {
    if (ticket.isEmpty) {
      throw BadCredentialsException('CAS ticket must not be empty');
    }
    return ticket;
  }
}
