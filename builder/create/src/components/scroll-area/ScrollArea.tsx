"use client";

import * as React from 'react';
import * as ScrollAreaPrimitive from '@radix-ui/react-scroll-area';
import styles from './scroll-area.module.css';

/** Radix scroll area with module-scoped scrollbar styling. */
function ScrollArea({ className, children, ...props }: React.ComponentProps<typeof ScrollAreaPrimitive.Root>) {
    return (
        <ScrollAreaPrimitive.Root className={`${styles.root} ${className ?? ''}`} {...props}>
            <ScrollAreaPrimitive.Viewport className={styles.viewport}>
                {children}
            </ScrollAreaPrimitive.Viewport>
            <ScrollBar />
            <ScrollAreaPrimitive.Corner />
        </ScrollAreaPrimitive.Root>
    );
}

function ScrollBar({
    className,
    orientation = 'vertical',
    ...props
}: React.ComponentProps<typeof ScrollAreaPrimitive.ScrollAreaScrollbar>) {
    return (
        <ScrollAreaPrimitive.ScrollAreaScrollbar
            orientation={orientation}
            className={`${styles.scrollbar} ${orientation === 'vertical' ? styles.vertical : styles.horizontal} ${className ?? ''}`}
            {...props}
        >
            <ScrollAreaPrimitive.ScrollAreaThumb className={styles.thumb} />
        </ScrollAreaPrimitive.ScrollAreaScrollbar>
    );
}

export { ScrollArea, ScrollBar };
