import type { ReactNode } from 'react';
import styles from './kbd.module.css';

/** True on Apple platforms, where the primary modifier is ⌘ rather than Ctrl. */
export const MOD_KEY =
    typeof navigator !== 'undefined' && /Mac|iPhone|iPad|iPod/.test(navigator.platform)
        ? '⌘'
        : 'Ctrl';

/** Small keycap badge used to advertise keyboard shortcuts. */
export function Kbd({ children }: { children: ReactNode }) {
    return <kbd className={styles.kbd}>{children}</kbd>;
}
