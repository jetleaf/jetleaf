import { ArrowsOutIcon } from '@phosphor-icons/react';
import { Bug, Check, History, Link2, Moon, Package, Sun, X, type LucideIcon } from 'lucide-react';
import { JSX, useRef, useEffect, useState } from 'react';
import { useTheme } from 'next-themes';
import { AnimatePresence, motion } from 'framer-motion';
import Metric from '../../types/metric';
import { useMobile } from '../../utils/hooks';
import Utils from '../../utils/Utility';
import ProjectConfig from '../../types/project_config';
import { Kbd, MOD_KEY } from '../../components/kbd/Kbd';
import styles from './header.module.css';

interface ExtendedHeaderProps {
    config: ProjectConfig;
    onRemovePackage: (packageId: string) => void;
}

interface ExtraHeaderProps {
    metric: Metric | null;
    metricLoading: boolean;
    issues: number | null;
    issuesLoading: boolean;
}

interface HeaderProps extends ExtraHeaderProps, ExtendedHeaderProps {
    selectedPackagesCount: number;
    onOpenHistory: () => void;
    onCopyConfigLink: () => void;
}

interface HeaderRightProps extends ExtraHeaderProps {
    onCopyConfigLink: () => void;
    onOpenHistory: () => void;
    /** Called after an option is used, so the mobile sheet can dismiss itself. */
    onAction?: () => void;
    /** Compact icons in the header, labeled rows in the bottom sheet. */
    variant?: 'compact' | 'list';
}

interface HeaderStatButtonProps {
    icon: React.ReactNode;
    label: string;
    count: string;
    tooltip: string;
    tone: 'issues' | 'generated';
    onClick?: () => void;
    activeTooltip: string | null;
    isClickDisabled: boolean;
    setActiveTooltip: (label: string | null) => void;
}

/** Shared body-scroll lock + Escape handling for header overlays. */
function useOverlay(isOpen: boolean, onClose: () => void): void {
    useEffect(() => {
        if (!isOpen) return;

        const previous = document.body.style.overflow;
        document.body.style.overflow = 'hidden';

        const onKeyDown = (event: KeyboardEvent) => {
            if (event.key === 'Escape') onClose();
        };
        window.addEventListener('keydown', onKeyDown);

        return () => {
            document.body.style.overflow = previous;
            window.removeEventListener('keydown', onKeyDown);
        };
    }, [isOpen, onClose]);
}

/** Header for the initializer: brand, shared right-side controls and package badge. */
export default function Header(props: HeaderProps) {
    const [isModalOpen, setIsModalOpen] = useState(false);
    const [isSheetOpen, setIsSheetOpen] = useState(false);
    const isSmall = useMobile(768);

    const rightProps: HeaderRightProps = {
        metric: props.metric,
        metricLoading: props.metricLoading,
        issues: props.issues,
        issuesLoading: props.issuesLoading,
        onCopyConfigLink: props.onCopyConfigLink,
        onOpenHistory: props.onOpenHistory,
    };

    return (
        <>
            <header className={styles.header}>
                <div className={styles.brand}>
                    <a href="https://jetleaf.hapnium.com" className={styles.brandLink}>
                        <img alt="Jetleaf logo" src="logo.png" width={30} height={30} />
                    </a>
                    <div className={styles.branding}>
                        <h1 className={styles.brandTitle}>Jetleaf Framework</h1>
                        <p className={styles.brandSubtitle}>Configure and generate your project</p>
                    </div>
                </div>

                {!isSmall && (
                    <div className={styles.right}>
                        <HeaderRight {...rightProps} />
                    </div>
                )}

                {isSmall && (
                    <button
                        type="button"
                        className={styles.iconButton}
                        onClick={() => setIsSheetOpen(true)}
                        aria-label="Open header options"
                    >
                        <ArrowsOutIcon size={17} weight="fill" />
                    </button>
                )}
            </header>

            <HeaderSheet
                isOpen={isSheetOpen}
                onClose={() => setIsSheetOpen(false)}
                {...rightProps}
            />

            <SelectedPackagesModal
                isOpen={isModalOpen}
                onClose={() => setIsModalOpen(false)}
                config={props.config}
                onRemovePackage={props.onRemovePackage}
            />
        </>
    );
}

/**
 * The one definition of everything that lives on the right of the header.
 * Rendered inline on desktop and inside the bottom sheet on small screens.
 */
function HeaderRight({
    metric,
    metricLoading,
    issues,
    issuesLoading,
    onCopyConfigLink,
    onOpenHistory,
    onAction,
    variant = 'compact',
}: HeaderRightProps): JSX.Element {
    const { resolvedTheme, setTheme } = useTheme();
    const isDark = resolvedTheme === 'dark';

    const themeOptions: {
        value: 'light' | 'dark';
        label: string;
        title: string;
        Icon: LucideIcon;
        active: boolean;
    }[] = [
        { value: 'light', label: 'Light', title: 'Light mode', Icon: Sun, active: !isDark },
        { value: 'dark', label: 'Dark', title: 'Dark mode', Icon: Moon, active: isDark },
    ];

    const actionOptions: {
        key: string;
        label: string;
        hint?: string;
        Icon: LucideIcon;
        onClick: () => void;
    }[] = [
        { key: 'copy-link', label: 'Copy Config Link', hint: `${MOD_KEY}L`, Icon: Link2, onClick: onCopyConfigLink },
        { key: 'history', label: 'Generation History', Icon: History, onClick: onOpenHistory },
    ];

    const run = (action: () => void) => {
        action();
        onAction?.();
    };

    const statsProps = { metric, metricLoading, issues, issuesLoading };

    if (variant === 'list') {
        return (
            <div className={styles.optionList}>
                <p className={styles.optionGroupTitle}>Appearance</p>
                {themeOptions.map(({ value, label, title, Icon, active }) => (
                    <button
                        key={value}
                        type="button"
                        className={`${styles.optionRow} ${active ? styles.optionRowActive : ''}`}
                        onClick={() => run(() => setTheme(value))}
                        aria-pressed={active}
                        title={title}
                    >
                        <span className={styles.optionIcon}><Icon size={16} /></span>
                        <span className={styles.optionLabel}>{label} mode</span>
                        {active && <Check className={styles.optionCheck} size={16} />}
                    </button>
                ))}

                <p className={styles.optionGroupTitle}>Workspace</p>
                {actionOptions.map(({ key, label, hint, Icon, onClick }) => (
                    <button key={key} type="button" className={styles.optionRow} onClick={() => run(onClick)}>
                        <span className={styles.optionIcon}><Icon size={16} /></span>
                        <span className={styles.optionLabel}>{label}</span>
                        {hint && <span className={styles.optionMeta}>{hint}</span>}
                    </button>
                ))}

                <p className={styles.optionGroupTitle}>Statistics</p>
                <HeaderStats {...statsProps} variant="list" />
            </div>
        );
    }

    return (
        <>
            <div className={styles.actions}>
                <div className={styles.themeToggle} role="group" aria-label="Color theme">
                    {themeOptions.map(({ value, label, title, Icon, active }) => (
                        <button
                            key={value}
                            type="button"
                            className={`${styles.themeButton} ${active ? styles.active : ''}`}
                            onClick={() => run(() => setTheme(value))}
                            aria-pressed={active}
                            aria-label={label}
                            title={title}
                        >
                            <Icon size={12} />
                        </button>
                    ))}
                </div>

                <button
                    type="button"
                    className={styles.iconButton}
                    onClick={() => run(onCopyConfigLink)}
                    title="Copy shareable config link"
                    aria-label="Copy shareable config link"
                >
                    <Link2 size={16} />
                    <Kbd>{MOD_KEY}L</Kbd>
                </button>

                <button
                    type="button"
                    className={styles.iconButton}
                    onClick={() => run(onOpenHistory)}
                    title="Generation history"
                    aria-label="Open generation history"
                >
                    <History size={16} />
                </button>
            </div>

            <HeaderStats {...statsProps} />
        </>
    );
}

/** Bottom sheet that hosts the shared right-side controls on small screens. */
function HeaderSheet({
    isOpen,
    onClose,
    ...rightProps
}: HeaderRightProps & { isOpen: boolean; onClose: () => void }): JSX.Element {
    useOverlay(isOpen, onClose);

    return (
        <AnimatePresence>
            {isOpen && (
                <>
                    <motion.div
                        className={styles.sheetOverlay}
                        initial={{ opacity: 0 }}
                        animate={{ opacity: 1 }}
                        exit={{ opacity: 0 }}
                        onClick={onClose}
                    />
                    <motion.div
                        key="header-sheet"
                        className={styles.sheet}
                        initial={{ y: '100%' }}
                        animate={{ y: 0 }}
                        exit={{ y: '100%' }}
                        transition={{ type: 'spring', damping: 28, stiffness: 320 }}
                        role="dialog"
                        aria-label="Header options"
                    >
                        <div className={styles.sheetHandle} />
                        <div className={styles.sheetHeader}>
                            <span className={styles.sheetTitle}>Options</span>
                            <button type="button" className={styles.iconButton} onClick={onClose} aria-label="Close options">
                                <X size={16} />
                            </button>
                        </div>
                        <div className={styles.sheetBody}>
                            <HeaderRight {...rightProps} variant="list" onAction={onClose} />
                        </div>
                    </motion.div>
                </>
            )}
        </AnimatePresence>
    );
}

/** A single metric button with a hover tooltip. */
function HeaderStatButton({
    icon,
    label,
    count,
    tooltip,
    tone,
    onClick,
    activeTooltip,
    isClickDisabled,
    setActiveTooltip,
}: HeaderStatButtonProps): JSX.Element {
    const autoHideRef = useRef<number | null>(null);
    const tooltipVisible = activeTooltip === label;

    const handleMouseEnter = () => {
        setActiveTooltip(label);
        if (autoHideRef.current) clearTimeout(autoHideRef.current);
        autoHideRef.current = window.setTimeout(() => setActiveTooltip(null), 2000);
    };

    useEffect(() => () => {
        if (autoHideRef.current) clearTimeout(autoHideRef.current);
    }, []);

    return (
        <div className={styles.statWrap}>
            <button
                type="button"
                className={styles.statButton}
                onClick={() => { if (!isClickDisabled && onClick) onClick(); }}
                onMouseEnter={handleMouseEnter}
                onMouseLeave={() => setActiveTooltip(null)}
                disabled={isClickDisabled}
                aria-label={tooltip}
            >
                <span className={tone === 'issues' ? styles.statIconIssues : styles.statIconGenerated}>
                    {icon}
                </span>
                <span>{count}</span>
            </button>
            {tooltipVisible && <div className={styles.statTooltip}>{tooltip}</div>}
        </div>
    );
}

/** Skeleton shown while metric data is loading. */
function HeaderStatSkeleton({ count = 2 }: { count?: number }): JSX.Element {
    return (
        <div className={styles.skeletonRow}>
            {Array.from({ length: count }).map((_, i) => (
                <div key={i} className={styles.skeleton} />
            ))}
        </div>
    );
}

/** Issues / generated-project counters. */
function HeaderStats({
    metric,
    metricLoading,
    issues,
    issuesLoading,
    variant = 'compact',
}: ExtraHeaderProps & { variant?: 'compact' | 'list' }): JSX.Element {
    const [activeTooltip, setActiveTooltip] = useState<string | null>(null);

    if (metricLoading || issuesLoading) return <HeaderStatSkeleton />;

    const generatedCount = Utils.formatNumber(metric?.totalCount ?? 0);
    const issueCount = Utils.formatNumber(issues ?? 0);

    if (variant === 'list') {
        return (
            <div className={styles.optionStats}>
                <button
                    type="button"
                    className={styles.optionRow}
                    onClick={() => window.open('https://github.com/jetleaf/jetleaf/issues', '_blank')}
                >
                    <span className={styles.optionIcon}><Bug size={16} /></span>
                    <span className={styles.optionLabel}>Open issues</span>
                    <span className={styles.optionMeta}>{issueCount}</span>
                </button>
                <div className={styles.optionRow}>
                    <span className={styles.optionIcon}><Package size={16} /></span>
                    <span className={styles.optionLabel}>Generated projects</span>
                    <span className={styles.optionMeta}>{generatedCount}</span>
                </div>
            </div>
        );
    }

    const buttons = [
        <HeaderStatButton
            key="issues"
            icon={<Bug size={15} />}
            label="Issues"
            count={issueCount}
            tooltip="Open GitHub issues"
            tone="issues"
            onClick={() => window.open('https://github.com/jetleaf/jetleaf/issues', '_blank')}
            activeTooltip={activeTooltip}
            isClickDisabled={issueCount === '0'}
            setActiveTooltip={setActiveTooltip}
        />,
        <HeaderStatButton
            key="generated"
            icon={<Package size={15} />}
            label="Generated"
            count={generatedCount}
            tooltip={metric?.generated ? `${generatedCount} generated projects` : 'No projects generated yet'}
            tone="generated"
            isClickDisabled={true}
            activeTooltip={activeTooltip}
            setActiveTooltip={setActiveTooltip}
        />,
    ];

    return <div className={styles.stats}>{buttons}</div>;
}

interface SelectedPackagesModalProps extends ExtendedHeaderProps {
    isOpen: boolean;
    onClose: () => void;
}

/** Right-side drawer listing selected packages. */
function SelectedPackagesModal(prop: SelectedPackagesModalProps) {
    const selectedPackages = prop.config.selectedPackages;
    useOverlay(prop.isOpen, prop.onClose);

    return (
        <AnimatePresence>
            {prop.isOpen && (
                <>
                    <motion.div
                        className={styles.drawerOverlay}
                        initial={{ opacity: 0 }}
                        animate={{ opacity: 1 }}
                        exit={{ opacity: 0 }}
                        onClick={prop.onClose}
                    />
                    <motion.div
                        key="drawer"
                        initial={{ x: '100%' }}
                        animate={{ x: 0 }}
                        exit={{ x: '100%' }}
                        transition={{ type: 'tween', duration: 0.22, ease: 'easeInOut' }}
                        className={styles.drawer}
                        onClick={event => event.stopPropagation()}
                        role="dialog"
                        aria-label="Selected packages"
                    >
                        <div className={styles.drawerHeader}>
                            <div>
                                <h2 className={styles.drawerTitle}>Selected Packages</h2>
                                <p className={styles.drawerSubtitle}>
                                    {selectedPackages.length === 0
                                        ? 'No selected package'
                                        : `${selectedPackages.length} selected ${selectedPackages.length === 1 ? 'package' : 'packages'}`}
                                </p>
                            </div>
                            <button type="button" className={styles.iconButton} onClick={prop.onClose} aria-label="Close modal">
                                <X size={16} />
                            </button>
                        </div>

                        <div className={styles.drawerBody}>
                            {selectedPackages.length === 0 ? (
                                <div className={styles.emptyState}>
                                    <Package size={32} className={styles.emptyIcon} />
                                    <p className={styles.emptyText}>No packages selected</p>
                                    <p className={styles.emptyHint}>Go to the marketplace and select packages to add them here.</p>
                                    <button type="button" className={styles.emptyButton} onClick={prop.onClose}>
                                        Close &amp; Select Packages
                                    </button>
                                </div>
                            ) : (
                                <div className={styles.packageList}>
                                    {selectedPackages.map(pkg => (
                                        <div key={pkg.id} className={styles.packageRow}>
                                            <div className={styles.packageInfo}>
                                                <p className={styles.packageName}>{pkg.name}</p>
                                                <p className={styles.packageVersion}>{pkg.version}</p>
                                                <p className={styles.packageDescription}>{pkg.shortDescription}</p>
                                            </div>
                                            <button
                                                type="button"
                                                className={styles.iconButton}
                                                onClick={() => prop.onRemovePackage(pkg.id)}
                                                aria-label={`Remove ${pkg.name}`}
                                            >
                                                <X size={16} />
                                            </button>
                                        </div>
                                    ))}
                                </div>
                            )}
                        </div>
                    </motion.div>
                </>
            )}
        </AnimatePresence>
    );
}
