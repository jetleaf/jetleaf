import { Clock, ExternalLink, GitBranch, X } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '../../components/dialog/Dialog';
import { ScrollArea } from '../../components/scroll-area/ScrollArea';
import Package from '../../types/package';
import Utils from '../../utils/Utility';
import styles from './package-information.module.css';

interface PackageInformationProps {
    package: Package | null;
    isOpen: boolean;
    onClose: () => void;
    isSelected: boolean;
    onToggle: () => void;
}

/** Detail modal for a single package in the marketplace. */
export default function PackageInformation({
    package: pkg,
    isOpen,
    onClose,
    isSelected,
    onToggle,
}: PackageInformationProps) {
    if (!pkg) return null;

    const latestPubspec = pkg.pub.latest.pubspec;
    const keywords = latestPubspec.keywords ?? [];
    const topics = latestPubspec.topics ?? [];

    return (
        <Dialog open={isOpen} onOpenChange={open => { if (!open) onClose(); }}>
            <DialogContent className={styles.modal} hideCloseButton>
                <DialogHeader className={styles.header}>
                    <div>
                        <DialogTitle className={styles.title}>{pkg.name}</DialogTitle>
                        <DialogDescription className={styles.description}>{pkg.shortDescription}</DialogDescription>
                    </div>
                    <button type="button" className={styles.closeButton} onClick={onClose} aria-label="Close package details">
                        <X size={16} />
                    </button>
                </DialogHeader>

                <div className={styles.badgeRow}>
                    <span className={styles.badge}>v{pkg.version}</span>
                    <span className={styles.badge}>
                        <Clock size={12} />
                        {Utils.formatRelativeTime(pkg.lastUpdated)}
                    </span>
                    {latestPubspec.repository && <span className={styles.badge}>Repository linked</span>}
                </div>

                <div className={styles.divider} />

                <ScrollArea className={styles.scroll}>
                    <div className={styles.content}>
                        {topics.length > 0 && (
                            <>
                                <section className={styles.section}>
                                    <h3 className={styles.sectionTitle}>Topics</h3>
                                    <div className={styles.chipRow}>
                                        {topics.map(topic => <span key={topic} className={styles.badge}>{topic}</span>)}
                                    </div>
                                </section>
                                <div className={styles.divider} />
                            </>
                        )}

                        {keywords.length > 0 && (
                            <>
                                <section className={styles.section}>
                                    <h3 className={styles.sectionTitle}>Keywords</h3>
                                    <div className={styles.chipRow}>
                                        {keywords.map(keyword => <span key={keyword} className={styles.badge}>{keyword}</span>)}
                                    </div>
                                </section>
                                <div className={styles.divider} />
                            </>
                        )}

                        {pkg.pub.versions.length > 0 && (
                            <>
                                <section className={styles.section}>
                                    <h3 className={styles.sectionTitle}>Versions</h3>
                                    <div className={styles.versionList}>
                                        {pkg.pub.versions.map(version => (
                                            <div key={version.version} className={styles.versionRow}>
                                                <strong>{version.version}</strong>
                                                <span>{Utils.formatRelativeTime(version.published)}</span>
                                            </div>
                                        ))}
                                    </div>
                                </section>
                                <div className={styles.divider} />
                            </>
                        )}

                        {latestPubspec.dependencies && Object.keys(latestPubspec.dependencies).length > 0 && (
                            <>
                                <section className={styles.section}>
                                    <h3 className={styles.sectionTitle}>Dependencies</h3>
                                    <div className={styles.chipRow}>
                                        {Object.keys(latestPubspec.dependencies).map(dep => (
                                            <span key={dep} className={styles.badge}>{dep}</span>
                                        ))}
                                    </div>
                                </section>
                                <div className={styles.divider} />
                            </>
                        )}

                        {latestPubspec.dev_dependencies && Object.keys(latestPubspec.dev_dependencies).length > 0 && (
                            <section className={styles.section}>
                                <h3 className={styles.sectionTitle}>Dev Dependencies</h3>
                                <div className={styles.chipRow}>
                                    {Object.keys(latestPubspec.dev_dependencies).map(dep => (
                                        <span key={dep} className={styles.badge}>{dep}</span>
                                    ))}
                                </div>
                            </section>
                        )}
                    </div>
                </ScrollArea>

                <div className={styles.divider} />

                <div className={styles.footer}>
                    <button
                        type="button"
                        className={isSelected ? styles.primaryButton : styles.secondaryButton}
                        onClick={() => { onToggle(); onClose(); }}
                    >
                        {isSelected ? 'Remove from Project' : 'Add to Project'}
                    </button>
                    {pkg.repository && (
                        <button
                            type="button"
                            className={styles.secondaryButton}
                            onClick={() => window.open(pkg.repository, '_blank')}
                        >
                            <GitBranch size={14} />
                            View Repository
                            <ExternalLink size={14} />
                        </button>
                    )}
                </div>
            </DialogContent>
        </Dialog>
    );
}
