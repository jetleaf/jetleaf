import React from 'react';
import OriginalCodeBlock from '@theme-original/CodeBlock';
import CodeWindow from '@site/src/components/CodeWindow';

type Props = React.ComponentProps<typeof OriginalCodeBlock>;

/**
 * Every fenced code block in the docs renders through CodeWindow, so code
 * shares one header, copy button and syntax theme across the site.
 */
export default function CodeBlock({ children, language, title, ...props }: Props) {
  if (typeof children === 'string') {
    return <CodeWindow code={children} language={language} filename={title} />;
  }

  return (
    <OriginalCodeBlock language={language} title={title} {...props}>
      {children}
    </OriginalCodeBlock>
  );
}
