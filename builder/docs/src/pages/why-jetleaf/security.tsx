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
          ..sessionManagement(
            (session) => session.sessionCreationPolicy(
              SessionCreationPolicy.stateless,
            ),
          )
          ..authenticationManager(manager)
          ..authorizeHttpRequests(
            (auth) => auth
                .requestMatchers(['/api/public/**']).permitAll()
                .anyRequest().authenticated(),
          ))
        .build();
`;

export default function WhySecurity() {
  return (
    <MarketingPage
      title="Security"
      description="Authentication providers, JWT and OAuth2, filter chains, method security and password hashing in jetleaf_security."
      eyebrow="Why Jetleaf / Security"
      heading="Security in the same container."
      lead="jetleaf_security adds authentication and authorization to the application you already have: providers, filter chains, JWT and OAuth2, method security and password hashers."
    >
      <PageSection title="A filter chain is a pod">
        <p>
          Declare a <code>SecurityFilterChain</code> as a pod. Each chain has an
          order and a request matcher, so public endpoints and protected APIs
          can have different rules. The framework's <code>FilterChainProxy</code>
          sends each request to the first matching chain.
        </p>
        <CodeWindow code={chainCode} filename="lib/security_config.dart" />
      </PageSection>

      <PageSection title="What the module covers">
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
            URL rules with roles and authorities, plus PreAuthorize, PostAuthorize,
            Secured and RolesAllowed.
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

      <PageSection title="Do it end to end">
        <p>
          The authentication guide adds username and password login, access and
          refresh tokens, separate public and protected chains, and method-level
          role checks to the blog API.
        </p>
        <NextLinks
          links={[
            {
              label: 'Authentication guide',
              to: '/docs/guides/authentication',
            },
            { label: 'Security reference', to: '/docs/ecosystem/security' },
          ]}
        />
      </PageSection>
    </MarketingPage>
  );
}
