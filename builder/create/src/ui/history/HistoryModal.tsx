import { Clock, Download, RotateCcw, Trash2, X } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogTitle } from '../../components/dialog/Dialog';
import Utils from '../../utils/Utility';
import type { HistoryEntry } from '../../utils/share';
import styles from './history-modal.module.css';

interface HistoryModalProps {
    isOpen: boolean;
    onClose: () => void;
    entries: HistoryEntry[];
    onRestore: (entry: HistoryEntry) => void;
    onDownloadAgain: (entry: HistoryEntry) => void;
    onRemove: (id: string) => void;
    onClear: () => void;
}

/** Compact modal listing recently generated configurations. */
export default function HistoryModal({
    isOpen,
    onClose,
    entries,
    onRestore,
    onDownloadAgain,
    onRemove,
    onClear,
}: HistoryModalProps) {
    return (
        <Dialog open={isOpen} onOpenChange={open => { if (!open) onClose(); }}>
            <DialogContent className={styles.modal} hideCloseButton>
                <div className={styles.header}>
                    <div>
                        <DialogTitle className={styles.title}>Generation History</DialogTitle>
                        <DialogDescription className={styles.description}>
                            Recently generated configurations — restore or download them again.
                        </DialogDescription>
                    </div>
                    <div className={styles.headerActions}>
                        {entries.length > 0 && (
                            <button type="button" className={styles.ghostButton} onClick={onClear}>
                                <Trash2 size={14} />
                                Clear
                            </button>
                        )}
                        <button type="button" className={styles.iconButton} onClick={onClose} aria-label="Close history">
                            <X size={16} />
                        </button>
                    </div>
                </div>

                <div className={styles.body}>
                    {entries.length === 0 ? (
                        <div className={styles.empty}>
                            <Clock size={32} className={styles.emptyIcon} />
                            <p className={styles.emptyText}>No projects generated yet.</p>
                            <p className={styles.emptyHint}>
                                Generate a project and it will appear here for quick restore.
                            </p>
                        </div>
                    ) : (
                        entries.map(entry => (
                            <div key={entry.id} className={styles.entry}>
                                <div className={styles.entryTop}>
                                    <span className={styles.entryName}>{entry.name}</span>
                                    <span className={styles.entryTime}>
                                        {Utils.formatRelativeTime(new Date(entry.timestamp).toISOString())}
                                        {' · '}
                                        {new Date(entry.timestamp).toLocaleString(undefined, {
                                            month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit',
                                        })}
                                    </span>
                                </div>

                                <div className={styles.entryPackages}>
                                    {entry.packageIds.length > 0
                                        ? entry.packageIds.map(id => id.replace(/^jetleaf_/, '')).join(' · ')
                                        : 'No extra packages'}
                                    {' — '}
                                    Jetleaf {entry.version?.version || '—'}
                                    {entry.generateDockerfile ? ' · Docker' : ''}
                                    {entry.resourceFileExtension ? ` · ${entry.resourceFileExtension}` : ''}
                                </div>

                                <div className={styles.entryActions}>
                                    <button type="button" className={styles.action} onClick={() => onRestore(entry)}>
                                        <RotateCcw size={14} />
                                        Restore Config
                                    </button>
                                    <button type="button" className={styles.action} onClick={() => onDownloadAgain(entry)}>
                                        <Download size={14} />
                                        Download Again
                                    </button>
                                    <button
                                        type="button"
                                        className={styles.removeButton}
                                        onClick={() => onRemove(entry.id)}
                                        aria-label={`Remove ${entry.name} from history`}
                                    >
                                        <Trash2 size={14} />
                                    </button>
                                </div>
                            </div>
                        ))
                    )}
                </div>
            </DialogContent>
        </Dialog>
    );
}
