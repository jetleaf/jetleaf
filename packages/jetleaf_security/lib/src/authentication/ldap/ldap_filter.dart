import './ldap_ber.dart';

/// {@template ldap_filter}
/// A search filter in the LDAP filter grammar.
///
/// Filters are a small tree: an item such as equality or presence, optionally
/// combined with `and`, `or` and `not`. Implementations write themselves into a
/// request with [writeTo], and the BER layer handles the tags. Values that come
/// from a user must be escaped with [escapeValue] before they are put into an
/// equality filter, or a crafted value can change the meaning of the filter.
///
/// ### Contract and invariants
/// - [writeTo] writes exactly one filter element.
/// - Implementations are immutable value objects.
///
/// ### Example
/// ```dart
/// final filter = LdapAndFilter([
///   const LdapPresenceFilter('objectClass'),
///   LdapEqualityFilter('uid', LdapFilter.escapeValue(username)),
/// ]);
/// ```
///
/// ### See Also
/// - [LdapEqualityFilter] and [LdapPresenceFilter] — the leaf filters.
/// - [LdapAndFilter], [LdapOrFilter], [LdapNotFilter] — the combinators.
/// {@endtemplate}
abstract interface class LdapFilter {
  /// {@template ldap_filter.write_to}
  /// Writes this filter into [writer].
  ///
  /// ### Parameters
  /// - [writer] — the request writer positioned where the filter belongs.
  /// {@endtemplate}
  void writeTo(LdapBerWriter writer);

  /// {@template ldap_filter.escape_value}
  /// Escapes a value for use inside a filter assertion per RFC 4515.
  ///
  /// The characters `\`, `*`, `(`, `)` and NUL are replaced with their
  /// backslash-hex form. Other characters pass through unchanged.
  ///
  /// ### Parameters
  /// - [value] — untrusted text.
  ///
  /// ### Returns
  /// The escaped text.
  /// {@endtemplate}
  static String escapeValue(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      buffer.write(switch (rune) {
        0x5C => r'\5c',
        0x2A => r'\2a',
        0x28 => r'\28',
        0x29 => r'\29',
        0x00 => r'\00',
        _ => String.fromCharCode(rune),
      });
    }
    return buffer.toString();
  }
}

/// {@template ldap_equality_filter}
/// `(attribute=value)` filter, encoded as context tag `[3]`.
///
/// ### Example
/// ```dart
/// LdapEqualityFilter('uid', LdapFilter.escapeValue(username));
/// ```
///
/// ### See Also
/// - [LdapFilter] — the contract.
/// {@endtemplate}
final class LdapEqualityFilter implements LdapFilter {
  /// Attribute description.
  final String attribute;

  /// Assertion value; escape untrusted input.
  final String value;

  /// {@macro ldap_equality_filter}
  ///
  /// ### Parameters
  /// - [attribute] — the attribute to compare.
  /// - [value] — the already-escaped assertion value.
  const LdapEqualityFilter(this.attribute, this.value);

  @override
  void writeTo(LdapBerWriter writer) {
    writer.writeContext(3, (filter) {
      filter.writeOctetString(attribute);
      filter.writeOctetString(value);
    });
  }
}

/// {@template ldap_presence_filter}
/// `(attribute=*)` filter, encoded as the primitive context tag `[7]`.
///
/// ### See Also
/// - [LdapFilter] — the contract.
/// {@endtemplate}
final class LdapPresenceFilter implements LdapFilter {
  /// Attribute that must be present.
  final String attribute;

  /// {@macro ldap_presence_filter}
  ///
  /// ### Parameters
  /// - [attribute] — the attribute to require.
  const LdapPresenceFilter(this.attribute);

  @override
  void writeTo(LdapBerWriter writer) {
    writer.writeContextPrimitive(7, attribute.codeUnits);
  }
}

/// {@template ldap_and_filter}
/// `(&(filter)(filter)...)` filter, encoded as context tag `[0]`.
///
/// ### See Also
/// - [LdapFilter] — the contract.
/// {@endtemplate}
final class LdapAndFilter implements LdapFilter {
  /// The combined filters; must not be empty.
  final List<LdapFilter> filters;

  /// {@macro ldap_and_filter}
  ///
  /// ### Parameters
  /// - [filters] — the filters to combine; copied unmodifiable.
  LdapAndFilter(Iterable<LdapFilter> filters)
    : filters = List.unmodifiable(filters);

  @override
  void writeTo(LdapBerWriter writer) {
    writer.writeContext(0, (and) {
      for (final filter in filters) {
        filter.writeTo(and);
      }
    });
  }
}

/// {@template ldap_or_filter}
/// `(|(filter)(filter)...)` filter, encoded as context tag `[1]`.
///
/// ### See Also
/// - [LdapFilter] — the contract.
/// {@endtemplate}
final class LdapOrFilter implements LdapFilter {
  /// The combined filters; must not be empty.
  final List<LdapFilter> filters;

  /// {@macro ldap_or_filter}
  ///
  /// ### Parameters
  /// - [filters] — the filters to combine; copied unmodifiable.
  LdapOrFilter(Iterable<LdapFilter> filters)
    : filters = List.unmodifiable(filters);

  @override
  void writeTo(LdapBerWriter writer) {
    writer.writeContext(1, (or) {
      for (final filter in filters) {
        filter.writeTo(or);
      }
    });
  }
}

/// {@template ldap_not_filter}
/// `(!(filter))` filter, encoded as context tag `[2]`.
///
/// ### See Also
/// - [LdapFilter] — the contract.
/// {@endtemplate}
final class LdapNotFilter implements LdapFilter {
  /// The negated filter.
  final LdapFilter filter;

  /// {@macro ldap_not_filter}
  ///
  /// ### Parameters
  /// - [filter] — the filter to negate.
  const LdapNotFilter(this.filter);

  @override
  void writeTo(LdapBerWriter writer) {
    writer.writeContext(2, (not) => filter.writeTo(not));
  }
}
