import * as React from 'react';
import styles from './input.module.css';

/** Native input with the shared crisp field surface. */
const Input = React.forwardRef<HTMLInputElement, React.ComponentProps<'input'>>(
    function Input({ className, ...props }, ref) {
        return (
            <input
                ref={ref}
                data-slot="input"
                className={`${styles.input} ${className ?? ''}`}
                {...props}
            />
        );
    },
);

export { Input };
