"use client";

import * as React from 'react';
import * as DialogPrimitive from '@radix-ui/react-dialog';
import { X } from 'lucide-react';
import styles from './dialog.module.css';

/** Thin wrappers around Radix Dialog. Layout lives in each section's CSS module. */
const Dialog = DialogPrimitive.Root;
const DialogTrigger = DialogPrimitive.Trigger;
const DialogPortal = DialogPrimitive.Portal;
const DialogClose = DialogPrimitive.Close;

const DialogOverlay = React.forwardRef<
    React.ComponentRef<typeof DialogPrimitive.Overlay>,
    React.ComponentPropsWithoutRef<typeof DialogPrimitive.Overlay>
>(function DialogOverlay({ className, ...props }, ref) {
    return (
        <DialogPrimitive.Overlay
            ref={ref}
            className={`jl-overlay ${className ?? ''}`}
            {...props}
        />
    );
});

type DialogContentProps = React.ComponentPropsWithoutRef<typeof DialogPrimitive.Content> & {
    hideCloseButton?: boolean;
};

const DialogContent = React.forwardRef<
    React.ComponentRef<typeof DialogPrimitive.Content>,
    DialogContentProps
>(function DialogContent({ className, children, hideCloseButton = false, ...props }, ref) {
    return (
        <DialogPortal>
            <DialogOverlay />
            <DialogPrimitive.Content
                ref={ref}
                className={className}
                {...props}
            >
                <DialogPrimitive.Title className={styles.srOnly}>
                    Jetleaf dialog
                </DialogPrimitive.Title>
                <DialogPrimitive.Description className={styles.srOnly}>
                    Dialog content
                </DialogPrimitive.Description>

                {children}

                {!hideCloseButton && (
                    <DialogPrimitive.Close className={styles.close} aria-label="Close dialog">
                        <X size={16} />
                    </DialogPrimitive.Close>
                )}
            </DialogPrimitive.Content>
        </DialogPortal>
    );
});

function DialogHeader({ className, ...props }: React.ComponentProps<'div'>) {
    return <div className={`${styles.header} ${className ?? ''}`} {...props} />;
}

function DialogTitle({
    className,
    ...props
}: React.ComponentProps<typeof DialogPrimitive.Title>) {
    return <DialogPrimitive.Title className={`${styles.title} ${className ?? ''}`} {...props} />;
}

function DialogDescription({
    className,
    ...props
}: React.ComponentProps<typeof DialogPrimitive.Description>) {
    return (
        <DialogPrimitive.Description
            className={`${styles.description} ${className ?? ''}`}
            {...props}
        />
    );
}

export {
    Dialog,
    DialogClose,
    DialogContent,
    DialogDescription,
    DialogHeader,
    DialogOverlay,
    DialogPortal,
    DialogTitle,
    DialogTrigger,
};
