import React from 'react';
import CodeWindow from '@site/src/components/CodeWindow';
import MarketingPage, {
  Card,
  CardGrid,
  NextLinks,
  PageSection,
} from '@site/src/components/MarketingPage';

export type DomainPackage = {
  name: string;
  desc: string;
};

type Props = {
  title: string;
  description: string;
  heading: string;
  lead: string;
  intro: string[];
  code?: string;
  codeFilename?: string;
  codeLanguage?: string;
  jetleaf: string[];
  packages: DomainPackage[];
  limits?: string;
  docs: Array<{ label: string; to: string }>;
};

export default function DomainPage({
  title,
  description,
  heading,
  lead,
  intro,
  code,
  codeFilename,
  codeLanguage,
  jetleaf,
  packages,
  limits,
  docs,
}: Props) {
  return (
    <MarketingPage
      title={title}
      description={description}
      eyebrow={`Platform / ${title}`}
      heading={heading}
      lead={lead}
    >
      <PageSection title="Where Jetleaf fits">
        {intro.map((paragraph) => (
          <p key={paragraph}>{paragraph}</p>
        ))}
        {code && (
          <CodeWindow
            code={code}
            language={codeLanguage}
            filename={codeFilename}
          />
        )}
      </PageSection>

      <PageSection title="What Jetleaf owns here">
        <ul>
          {jetleaf.map((item) => (
            <li key={item}>{item}</li>
          ))}
        </ul>
      </PageSection>

      <PageSection title="Packages to reach for">
        <p>
          The Dart community already covers this part. Add these beside Jetleaf
          instead of rebuilding them.
        </p>
        <CardGrid columns={2}>
          {packages.map((pkg) => (
            <Card
              key={pkg.name}
              title={pkg.name}
              href={`https://pub.dev/packages/${pkg.name}`}
            >
              {pkg.desc}
            </Card>
          ))}
        </CardGrid>
      </PageSection>

      {limits && (
        <PageSection title="Reality check">
          <p>{limits}</p>
        </PageSection>
      )}

      <PageSection title="Read more">
        <NextLinks links={docs} />
      </PageSection>
    </MarketingPage>
  );
}
