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

/// 🏢 **JetLeaf Multi-Tenancy Library**
///
/// Exposes the tenant context and the client decorators that apply it:
/// - [TenantContext] — zone-scoped current tenant.
/// - [TenantResolver] with [FixedTenantResolver] and [HeaderTenantResolver].
/// - [TenantAwareDatabaseClient] — scopes document operations and delegates
///   SQL predicate rendering to a [SqlTenantPredicateRenderer].
///
/// ### Usage Example
/// ```dart
/// import 'package:jetleaf_data/tenancy.dart';
///
/// TenantContext.run('acme', () async {
///   final invoices = await invoiceRepository.findAll();
/// });
/// ```
library;

export './src/tenancy/tenant_aware_database_client.dart';
export './src/tenancy/tenant_context.dart';
export './src/tenancy/tenant_resolver.dart';
