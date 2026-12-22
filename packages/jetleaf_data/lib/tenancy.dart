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

/// {@template jetleaf_data_tenancy_library}
/// 🏢 **JetLeaf Multi-Tenancy Library**
///
/// The tenant context and the client decorators that apply it:
/// - [TenantContext] - the zone-scoped current tenant.
/// - [TenantResolver] with [FixedTenantResolver] and [HeaderTenantResolver],
///   resolving a tenant from a [TenantResolutionContext].
/// - [TenantAwareDatabaseClient] - scopes document operations and delegates
///   SQL predicate rendering to a [SqlTenantPredicateRenderer] that produces a
///   [TenantSqlPredicate].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/tenancy.dart';
///
/// await TenantContext.run('acme', () async {
///   final invoices = await invoiceRepository.findAll();
/// });
/// ```
/// {@endtemplate}
library;

export './src/tenancy/tenant_aware_database_client.dart';
export './src/tenancy/tenant_context.dart';
export './src/tenancy/tenant_resolver.dart';