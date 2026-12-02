import './styles/global.css';

import { createRoot, type Root } from 'react-dom/client';
import { ThemeProvider } from 'next-themes';
import App from './ui/app/App';

const container = document.getElementById('root')!;

/** Reuse the root across HMR reloads so we never create a second renderer. */
let root: Root;

if (!(window as unknown as { __react_root?: Root }).__react_root) {
    root = createRoot(container);
    (window as unknown as { __react_root?: Root }).__react_root = root;
} else {
    root = (window as unknown as { __react_root: Root }).__react_root;
}

root.render(
    <ThemeProvider attribute="class" defaultTheme="system" enableSystem disableTransitionOnChange>
        <App />
    </ThemeProvider>,
);
