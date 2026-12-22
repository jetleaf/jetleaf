// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tenant_resolution_context}
/// Immutable input handed to a [TenantResolver].
///
/// It carries the request-scoped data a resolver may inspect. Today that is
/// the header map, modelled explicitly so resolvers stay decoupled from any
/// particular HTTP server or request type.
///
/// ### See Also
/// - [TenantResolver]
/// - [HeaderTenantResolver]
/// {@endtemplate}
final class TenantResolutionContext with EqualsAndHashCode {
  /// {@template jetleaf_tenant_resolution_context_class}
  /// Reflective [Class] handle for [TenantResolutionContext].
  /// {@endtemplate}
  static final Class<TenantResolutionContext> CLASS = Class<TenantResolutionContext>(null, PackageNames.DATA);

  /// {@template jetleaf_tenant_resolution_context_headers}
  /// Request headers, matched case-insensitively by [getHeader].
  ///
  /// Stored by reference; the map is expected to be immutable for the lifetime
  /// of the context.
  /// {@endtemplate}
  final Map<String, String> _headers;

  /// {@template jetleaf_tenant_resolution_context_constructor}
  /// Creates a resolution context.
  ///
  /// ### Parameters
  /// - [headers]: request headers. Defaults to an empty map.
  /// {@endtemplate}
  const TenantResolutionContext({Map<String, String> headers = const {}}) : _headers = headers;

  /// {@template jetleaf_tenant_resolution_context_get_headers}
  /// Returns the header map as given.
  ///
  /// ### Returns
  /// The map passed to the constructor, without a copy.
  /// {@endtemplate}
  Map<String, String> getHeaders() => _headers;

  /// {@template jetleaf_tenant_resolution_context_get_header}
  /// Returns the value of [name], matching header names case-insensitively.
  ///
  /// ### Parameters
  /// - [name]: the header name.
  ///
  /// ### Returns
  /// The header value, or `null` when absent.
  /// {@endtemplate}
  String? getHeader(String name) {
    final direct = _headers[name];
    if (direct != null) {
      return direct;
    }

    final lower = name.toLowerCase();
    for (final entry in _headers.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value;
      }
    }

    return null;
  }

  @override
  List<Object?> equalizedProperties() => [_headers];
}

/// {@template jetleaf_tenant_resolver}
/// Strategy that determines the tenant for the current unit of work.
///
/// Implementations range from a constant (single-tenant tests,
/// [FixedTenantResolver]) to request inspection ([HeaderTenantResolver]) or a
/// lookup against an identity store. Resolution may be asynchronous, hence the
/// [FutureOr] return type.
///
/// ### Contract and invariants
/// - A `null` return means "no tenant could be determined"; callers decide
///   whether that is an error or means "no tenant filtering".
/// - Implementations should be stateless or safely shareable; the context is
///   passed per call.
///
/// ### See Also
/// - [FixedTenantResolver]
/// - [HeaderTenantResolver]
/// - [TenantResolutionContext]
/// {@endtemplate}
abstract interface class TenantResolver {
  /// {@template jetleaf_tenant_resolver_class}
  /// Reflective [Class] handle for [TenantResolver].
  /// {@endtemplate}
  static final Class<TenantResolver> CLASS = Class<TenantResolver>(null, PackageNames.DATA);

  /// {@template jetleaf_tenant_resolver_resolve}
  /// Resolves the tenant identifier for [context].
  ///
  /// ### Parameters
  /// - [context]: request-scoped data available to the resolver.
  ///
  /// ### Returns
  /// The tenant identifier, or `null` when it cannot be determined. May be a
  /// [Future] for resolvers that perform I/O.
  /// {@endtemplate}
  FutureOr<String?> resolve(TenantResolutionContext context);
}

/// {@template jetleaf_fixed_tenant_resolver}
/// [TenantResolver] that always returns the same tenant.
///
/// Useful for single-tenant deployments, background jobs and tests. The
/// [context] is ignored, and a `null` tenant id models "no tenant".
///
/// ### See Also
/// - [TenantResolver]
/// {@endtemplate}
final class FixedTenantResolver implements TenantResolver {
  /// {@template jetleaf_fixed_tenant_resolver_class}
  /// Reflective [Class] handle for [FixedTenantResolver].
  /// {@endtemplate}
  static final Class<FixedTenantResolver> CLASS = Class<FixedTenantResolver>(null, PackageNames.DATA);

  /// {@template jetleaf_fixed_tenant_resolver_tenant_id_field}
  /// The tenant returned for every resolution, or `null` for "no tenant".
  ///
  /// Captured by the constructor and exposed through [getTenantId].
  /// {@endtemplate}
  final String? _tenantId;

  /// {@template jetleaf_fixed_tenant_resolver_constructor}
  /// Creates a resolver pinned to `tenantId`.
  ///
  /// ### Parameters
  /// - `tenantId`: the tenant to return on every call, or `null` to model "no
  ///   tenant". Stored as given and exposed through [getTenantId].
  /// {@endtemplate}
  const FixedTenantResolver(this._tenantId);

  /// {@template jetleaf_fixed_tenant_resolver_get_tenant_id}
  /// Returns the pinned tenant.
  ///
  /// ### Returns
  /// The value passed to the constructor, possibly `null`.
  /// {@endtemplate}
  String? getTenantId() => _tenantId;

  @override
  FutureOr<String?> resolve(TenantResolutionContext context) => _tenantId;
}

/// {@template jetleaf_header_tenant_resolver}
/// [TenantResolver] that reads the tenant from a request header.
///
/// The lookup is case-insensitive and the header value is trimmed; an empty
/// value is treated as absent. When [fallbackHeader] is supplied and the
/// primary header is missing, the fallback is consulted, which helps during a
/// migration between header names.
///
/// ### Example
/// ```dart
/// final resolver = HeaderTenantResolver(headerName: 'X-Tenant-Id');
/// await resolver.resolve(TenantResolutionContext(
///   headers: {'x-tenant-id': 'acme'},
/// )); // acme
/// ```
///
/// ### See Also
/// - [TenantResolver]
/// - [TenantResolutionContext]
/// {@endtemplate}
final class HeaderTenantResolver implements TenantResolver {
  /// {@template jetleaf_header_tenant_resolver_class}
  /// Reflective [Class] handle for [HeaderTenantResolver].
  /// {@endtemplate}
  static final Class<HeaderTenantResolver> CLASS = Class<HeaderTenantResolver>(null, PackageNames.DATA);

  /// {@template jetleaf_header_tenant_resolver_default_header}
  /// Header consulted when no name is supplied: `X-Tenant-Id`.
  ///
  /// It is the default for the constructor's `headerName`, so callers that do
  /// not configure a header read the conventional one.
  /// {@endtemplate}
  static const String defaultHeader = 'X-Tenant-Id';

  /// {@template jetleaf_header_tenant_resolver_header_name_field}
  /// Primary header consulted by [resolve].
  ///
  /// Defaults to [defaultHeader] and is exposed through [getHeaderName].
  /// {@endtemplate}
  final String _headerName;

  /// {@template jetleaf_header_tenant_resolver_fallback_header_field}
  /// Secondary header consulted when the primary one has no usable value.
  ///
  /// `null` when no fallback was configured. Exposed through
  /// [getFallbackHeader].
  /// {@endtemplate}
  final String? _fallbackHeader;

  /// {@template jetleaf_header_tenant_resolver_constructor}
  /// Creates the resolver.
  ///
  /// ### Parameters
  /// - [headerName]: primary header. Defaults to [defaultHeader].
  /// - [fallbackHeader]: optional secondary header, consulted only when the
  ///   primary value is missing or blank.
  /// {@endtemplate}
  const HeaderTenantResolver({String headerName = defaultHeader, String? fallbackHeader})
      : _headerName = headerName,
        _fallbackHeader = fallbackHeader;

  /// {@template jetleaf_header_tenant_resolver_get_header_name}
  /// Returns the primary header name.
  ///
  /// ### Returns
  /// The configured header, [defaultHeader] unless overridden.
  /// {@endtemplate}
  String getHeaderName() => _headerName;

  /// {@template jetleaf_header_tenant_resolver_get_fallback_header}
  /// Returns the fallback header name, if any.
  ///
  /// ### Returns
  /// The configured fallback, or `null` when none was set.
  /// {@endtemplate}
  String? getFallbackHeader() => _fallbackHeader;

  /// {@template jetleaf_header_tenant_resolver_normalize}
  /// Trims [value] and treats blank as absent.
  ///
  /// Header values may carry surrounding whitespace, and an empty header is
  /// not a usable tenant, so both collapse to `null`. That lets the caller
  /// fall through to the fallback header.
  /// {@endtemplate}
  String? _normalize(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  @override
  FutureOr<String?> resolve(TenantResolutionContext context) {
    final primary = _normalize(context.getHeader(_headerName));
    if (primary != null) {
      return primary;
    }

    final fallback = _fallbackHeader;
    return fallback == null ? null : _normalize(context.getHeader(fallback));
  }
}