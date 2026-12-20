import React from 'react';
import Link from '@docusaurus/Link';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import rehypeRaw from 'rehype-raw';
import CodeWindow from '@site/src/components/CodeWindow';

type CodeProps = {
  className?: string;
  children?: React.ReactNode;
};

function Pre({ children }: { children?: React.ReactNode }) {
  const child = React.Children.toArray(children)[0];

  if (React.isValidElement(child)) {
    const props = child.props as CodeProps;
    if (typeof props.children === 'string') {
      const language = /language-([\w-]+)/.exec(props.className ?? '')?.[1];
      return <CodeWindow code={props.children} language={language} />;
    }
  }

  return <pre>{children}</pre>;
}

/**
 * Renders README and CHANGELOG markdown from pub.dev archives. Code fences go
 * through CodeWindow, like every other code block on the site.
 */
export default function Markdown({ children }: { children: string }) {
  return (
    <ReactMarkdown
      remarkPlugins={[remarkGfm]}
      rehypePlugins={[rehypeRaw]}
      components={{
        pre: Pre,
        a: ({ href = '', children: linkChildren }) => {
          if (href.startsWith('http')) {
            return (
              <a href={href} target="_blank" rel="noreferrer">
                {linkChildren}
              </a>
            );
          }
          if (href.startsWith('#')) {
            return <a href={href}>{linkChildren}</a>;
          }
          if (href.startsWith('/')) {
            return <Link to={href}>{linkChildren}</Link>;
          }
          return (
            <a
              href={`https://github.com/jetleaf/jetleaf/blob/main/${href}`}
              target="_blank"
              rel="noreferrer"
            >
              {linkChildren}
            </a>
          );
        },
        img: ({ src = '', alt = '' }) => (
          <img
            src={
              src.startsWith('http') || src.startsWith('/')
                ? src
                : `https://raw.githubusercontent.com/jetleaf/jetleaf/main/${src}`
            }
            alt={alt}
            loading="lazy"
          />
        ),
      }}
    >
      {children}
    </ReactMarkdown>
  );
}
