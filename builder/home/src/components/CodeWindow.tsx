import React, { useState } from 'react';
import { Highlight, Prism, themes } from 'prism-react-renderer';

// prism-react-renderer ships the core Prism bundle without Dart.
// Register the language once before the first highlight.
const globalScope = globalThis as unknown as { Prism?: typeof Prism };
if (!globalScope.Prism) {
  globalScope.Prism = Prism;
}
// eslint-disable-next-line @typescript-eslint/no-require-imports
if (!Prism.languages.dart) {
  require('prismjs/components/prism-dart');
}

type Props = {
  code: string;
  language?: string;
  filename?: string;
  showLineNumbers?: boolean;
  /** Text to copy when it differs from what is displayed, such as a live preview. */
  copyCode?: string;
};

export default function CodeWindow({
  code,
  language = 'dart',
  filename,
  showLineNumbers = false,
  copyCode,
}: Props) {
  // Code windows use the dark code surface in both modes.
  const theme = themes.vsDark;
  const [copied, setCopied] = useState(false);

  const copy = async () => {
    try {
      await navigator.clipboard.writeText((copyCode ?? code).trim());
      setCopied(true);
      setTimeout(() => setCopied(false), 1400);
    } catch {
      setCopied(false);
    }
  };

  return (
    <div className="jl-code-window">
      <div className="jl-code-window__bar">
        <span className="jl-code-window__dot jl-code-window__dot--red" />
        <span className="jl-code-window__dot jl-code-window__dot--yellow" />
        <span className="jl-code-window__dot jl-code-window__dot--green" />
        {filename && <span className="jl-code-window__filename">{filename}</span>}
        <button
          type="button"
          className="jl-code-window__copy"
          onClick={copy}
          aria-label="Copy code"
        >
          {copied ? 'Copied' : 'Copy'}
        </button>
      </div>
      <Highlight theme={theme} code={code.trim()} language={language}>
        {({ className, style, tokens, getLineProps, getTokenProps }) => (
          <pre
            className={`${className} jl-code-window__pre`}
            style={{ ...style, background: 'transparent' }}
          >
            <code>
              {tokens.map((line, i) => {
                const lineProps = getLineProps({ line });
                return (
                  <div
                    key={i}
                    {...lineProps}
                    className={`${lineProps.className ?? ''} jl-code-window__line`}
                  >
                    {showLineNumbers && (
                      <span className="jl-code-window__lineno">{i + 1}</span>
                    )}
                    {line.map((token, key) => (
                      <span key={key} {...getTokenProps({ token })} />
                    ))}
                  </div>
                );
              })}
            </code>
          </pre>
        )}
      </Highlight>
    </div>
  );
}
