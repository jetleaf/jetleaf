import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/authorization.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';
import 'package:jetleaf_security/oauth2.dart';

/// Non-generic view of the document authorization rule.
///
/// The rule is a real [AuthorizationManager], but the probe and the Pod wiring
/// address it through this interface so the container never has to reify the
/// generic manager type.
abstract interface class DocumentAccessRule {
  /// Decides access for [authentication] in [context].
  AuthorizationDecision decide(Authentication? authentication, Object? context);
}

/// Read-only view of the security contracts wired into the running context.
///
/// A probe is registered once per boot path, so the checks can compare what the
/// container injected rather than what a configuration merely declared.
abstract interface class WiringProbe {
  /// `default` or `custom`, matching the active wiring.
  String obtainMode();

  /// Injected contracts keyed by their contract name.
  Map<String, Object> obtainComponents();

  /// The injected authentication manager.
  ProviderManager obtainProviderManager();
}

/// Concrete probe assembled by a wiring configuration.
///
/// It holds every contract by its interface type, so a probe built for the
/// default wiring and one built for the custom wiring differ only in the
/// instances the container supplied.
final class SecurityWiringProbe implements WiringProbe {
  final String _mode;
  final PasswordEncoder _passwordEncoder;
  final UserDetailsService _userDetailsService;
  final ProviderManager _providerManager;
  final DocumentAccessRule _authorizationManager;
  final PermissionEvaluator _permissionEvaluator;
  final AclRepository _aclRepository;
  final AclCache _aclCache;
  final AclAuditor _aclAuditor;
  final JwtDecoder _jwtDecoder;
  final JwkSource _jwkSource;
  final OAuth2AccessTokenResponseClient _accessTokenResponseClient;
  final OpaqueTokenIntrospector _opaqueTokenIntrospector;
  final AuthenticationEventPublisher _eventPublisher;
  final SessionRegistry _sessionRegistry;
  final UserDetailsChecker _userDetailsChecker;
  final UserCache _userCache;
  final AuthenticationTrustResolver _trustResolver;

  SecurityWiringProbe(
    this._mode, {
    required PasswordEncoder passwordEncoder,
    required UserDetailsService userDetailsService,
    required ProviderManager providerManager,
    required DocumentAccessRule authorizationManager,
    required PermissionEvaluator permissionEvaluator,
    required AclRepository aclRepository,
    required AclCache aclCache,
    required AclAuditor aclAuditor,
    required JwtDecoder jwtDecoder,
    required JwkSource jwkSource,
    required OAuth2AccessTokenResponseClient accessTokenResponseClient,
    required OpaqueTokenIntrospector opaqueTokenIntrospector,
    required AuthenticationEventPublisher eventPublisher,
    required SessionRegistry sessionRegistry,
    required UserDetailsChecker userDetailsChecker,
    required UserCache userCache,
    required AuthenticationTrustResolver trustResolver,
  })  : _passwordEncoder = passwordEncoder,
        _userDetailsService = userDetailsService,
        _providerManager = providerManager,
        _authorizationManager = authorizationManager,
        _permissionEvaluator = permissionEvaluator,
        _aclRepository = aclRepository,
        _aclCache = aclCache,
        _aclAuditor = aclAuditor,
        _jwtDecoder = jwtDecoder,
        _jwkSource = jwkSource,
        _accessTokenResponseClient = accessTokenResponseClient,
        _opaqueTokenIntrospector = opaqueTokenIntrospector,
        _eventPublisher = eventPublisher,
        _sessionRegistry = sessionRegistry,
        _userDetailsChecker = userDetailsChecker,
        _userCache = userCache,
        _trustResolver = trustResolver;

  @override
  String obtainMode() => _mode;

  @override
  ProviderManager obtainProviderManager() => _providerManager;

  @override
  Map<String, Object> obtainComponents() => {
        'PasswordEncoder': _passwordEncoder,
        'UserDetailsService': _userDetailsService,
        'ProviderManager': _providerManager,
        'AuthorizationManager': _authorizationManager,        'PermissionEvaluator': _permissionEvaluator,
        'AclRepository': _aclRepository,
        'AclCache': _aclCache,
        'AclAuditor': _aclAuditor,
        'JwtDecoder': _jwtDecoder,
        'JwkSource': _jwkSource,
        'OAuth2AccessTokenResponseClient': _accessTokenResponseClient,
        'OpaqueTokenIntrospector': _opaqueTokenIntrospector,
        'AuthenticationEventPublisher': _eventPublisher,
        'SessionRegistry': _sessionRegistry,
        'UserDetailsChecker': _userDetailsChecker,
        'UserCache': _userCache,
        'AuthenticationTrustResolver': _trustResolver,
      };
}
