import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

const chainCode = `
@Pod()
SecurityFilterChain apiChain(AuthenticationManager manager) =>
    (HttpSecurity()
          ..securityMatcher(PathPatternMatcher('/api/**'))
          ..order(0)
          ..csrf((csrf) => csrf.disable())
          ..sessionManagement(
            (session) => session.sessionCreationPolicy(
              SessionCreationPolicy.stateless,
            ),
          )
          ..authenticationManager(manager)
          ..exceptionHandling((exceptions) {
            exceptions.authenticationEntryPoint(
              const BearerAuthenticationEntryPoint(realm: 'my-api'),
            );
            exceptions.accessDeniedHandler(const JsonAccessDeniedHandler());
          })
          ..authorizeHttpRequests(
            (auth) => auth
                .requestMatchers(['/api/public/**']).permitAll()
                .requestMatchers(['/api/admin/**']).hasRole('ADMIN')
                .anyRequest().authenticated(),
          ))
        .build();
`;

export default function PlatformSecurity() {
  return (
    <MarketingPage
      title="Security"
      description="Authentication providers, filter chains, JWT and OAuth2, method security and password hashing in jetleaf_security."
      eyebrow="Platform / Security"
      heading="Security in the same container."
      lead="jetleaf_security adds authentication and authorization to the application you already have. You compose providers and filter chains as pods, then decide which URLs and methods they protect."
    >
      <PageSection title="The shape">
        <p>
          An <code>AuthenticationManager</code> delegates to providers. A
          provider either verifies a username and password or validates a
          bearer token. One or more <code>SecurityFilterChain</code> pods match
          requests, apply session and CSRF rules, and set authorization policy.
          <code>FilterChainProxy</code> sends each request to the first matching
          chain. Method security adds a second gate inside the container.
        </p>
        <CodeWindow code={chainCode} filename="lib/security_config.dart" />
      </PageSection>

      <PageSection title="What you get">
        <CardGrid>
          <Card title="Authentication" to="/docs/ecosystem/security">
            ProviderManager, DaoAuthenticationProvider, UserDetailsService and
            custom providers.
          </Card>
          <Card title="JWT and OAuth2" to="/docs/ecosystem/security">
            HMAC token providers, claim extraction, validators, JWK sets and
            provider-specific OAuth2 flows.
          </Card>
          <Card title="Authorization" to="/docs/ecosystem/security">
            URL rules with roles and authorities, plus PreAuthorize,
            PostAuthorize, Secured and RolesAllowed.
          </Card>
          <Card title="Password hashing" to="/docs/ecosystem/security">
            A delegating encoder with Argon2id, BCrypt and PBKDF2, including
            async variants.
          </Card>
          <Card title="Sessions and CSRF" to="/docs/ecosystem/security">
            Stateless, never, ifRequired or always sessions, with CSRF and CORS
            configured per chain.
          </Card>
          <Card title="Authentication events" to="/docs/ecosystem/security">
            Success and failure events that any listener pod can observe.
          </Card>
        </CardGrid>
      </PageSection>

      <PageSection title="What you are responsible for">
        <ul>
          <li>
            Composing the chains. A public login chain needs a lower
            <code>order</code> than the API chain, or it will be blocked before
            your handler runs.
          </li>
          <li>
            Choosing the session policy. Use <code>stateless</code> for bearer
            tokens, and keep CSRF enabled for cookie sessions.
          </li>
          <li>
            Storing and rotating secrets. Signing keys, refresh-token state and
            database credentials do not belong in source control.
          </li>
          <li>
            Providing JSON entry points and access-denied handlers if you want
            API-shaped 401 and 403 responses.
          </li>
          <li>
            Rerunning <code>jl build</code> after changing method-security
            annotations so the generated proxies stay in sync.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Migrating from Spring Security">
        <ul>
          <li>
            <code>@EnableWebSecurity</code> and
            <code>@EnableMethodSecurity</code> exist. Method security options
            include <code>prePostEnabled</code>, <code>securedEnabled</code> and
            <code>jsr250Enabled</code>.
          </li>
          <li>
            A <code>SecurityFilterChain</code> is a <code>@Pod</code>, built
            with <code>HttpSecurity</code>. The DSL is similar but not
            identical.
          </li>
          <li>
            <code>@PreAuthorize</code>, <code>@PostAuthorize</code>,
            <code>@Secured</code> and <code>@RolesAllowed</code> are supported.
          </li>
          <li>
            <code>JwtTokenProvider.hmac</code> is an
            <code>AuthenticationProvider</code> as well as a token source, so it
            plugs into <code>ProviderManager</code> directly.
          </li>
          <li>
            The filter catalogue is smaller than Spring Security's. Check the
            security reference for what exists before assuming a filter is
            available.
          </li>
        </ul>
      </PageSection>

      <PageSection title="Trade-offs">
        <ul>
          <li>
            You assemble the chain. That is flexible and easy to misconfigure.
            Write integration tests for 401 and 403 paths, not just success.
          </li>
          <li>
            The module verifies tokens and authenticates users. It is not a
            full authorization server or identity provider.
          </li>
          <li>
            Password hashing is deliberately expensive. Use the async variants
            on request paths.
          </li>
        </ul>
        <NextLinks
          links={[
            { label: 'Authentication guide', to: '/docs/guides/authentication' },
            { label: 'Security reference', to: '/docs/ecosystem/security' },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
