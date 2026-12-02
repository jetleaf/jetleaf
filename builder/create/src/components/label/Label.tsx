import * as React from 'react';
import styles from './label.module.css';

/** Plain, accessible label. */
function Label({ className, ...props }: React.ComponentProps<'label'>) {
    return <label className={`${styles.label} ${className ?? ''}`} {...props} />;
}

export { Label };
