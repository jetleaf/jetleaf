import { JSX, useMemo, useState } from 'react';
import { Check, Download, Eye, File, Folder, Link2, Loader2, Terminal, X } from 'lucide-react';
import { toast } from 'sonner';
import { Kbd, MOD_KEY } from '../../components/kbd/Kbd';
import ProjectConfig, { ProjectStructure } from '../../types/project_config';
import Utils from '../../utils/Utility';
import { buildCliCommand, copyText } from '../../utils/share';
import styles from './project-summary.module.css';

interface ProjectSummaryProps {
    config: ProjectConfig;
    onRemovePackage: (packageId: string) => void;
    onGenerate: () => void;
    isValid: boolean;
    onOpenPreview: () => void;
    onCopyConfigLink: () => void;
}

/** Live summary: selected packages, CLI command, file tree and primary CTAs. */
export default function ProjectSummary({
    config,
    onRemovePackage,
    onGenerate,
    isValid,
    onOpenPreview,
    onCopyConfigLink,
}: ProjectSummaryProps) {
    const [copied, setCopied] = useState(false);
    const selectedPackages = config.selectedPackages;

    const getFileIcon = (name: string, type: 'file' | 'folder'): JSX.Element => {
        if (type === 'folder') return <Folder size={16} />;
        for (const key in Utils.FILE_ICONS) {
            if (name.endsWith(key) || name === key) return Utils.FILE_ICONS[key];
        }
        return <File size={16} />;
    };

    const structure = useMemo(() => config.buildStructure(), [
        config.projectName,
        config.description,
        config.includeExamples,
        config.generateDockerfile,
        config.addCICD,
        config.selectedPackages,
        config.addAnalysisOptions,
        config.addGitIgnore,
        config.version,
        config.resourceFileExtension,
    ]);

    const renderTree = (node: ProjectStructure, level = 0): JSX.Element => (
        <div key={node.name} style={{ margin: '4px 0' }}>
            <div className={styles.treeRow} style={{ marginLeft: level * 14 }}>
                {getFileIcon(node.name, node.type)}
                <span className={styles.treeLabel}>
                    {node.name}{node.type === 'folder' ? '/' : ''}
                </span>
            </div>
            {node.children?.map(child => renderTree(child, level + 1.8))}
        </div>
    );

    const cliCommand = buildCliCommand(config);

    const copyCli = async () => {
        const ok = await copyText(cliCommand);
        if (!ok) {
            toast.error('Could not copy the CLI command');
            return;
        }
        setCopied(true);
        toast.success('CLI command copied');
        window.setTimeout(() => setCopied(false), 1600);
    };

    return (
        <div className={styles.root}>
            <h2 className={styles.title}>Project Summary</h2>

            {selectedPackages.length > 0 && (
                <section className={styles.section}>
                    <h3 className={styles.sectionTitle}>
                        {selectedPackages.length} Selected {selectedPackages.length === 1 ? 'Package' : 'Packages'}
                    </h3>
                    <div className={styles.packageList}>
                        {selectedPackages.map(pkg => (
                            <div key={pkg.id} className={styles.packageRow}>
                                <div className={styles.packageInfo}>
                                    <p className={styles.packageName}>{pkg.name}</p>
                                    <p className={styles.packageVersion}>{pkg.version}</p>
                                </div>
                                <button
                                    type="button"
                                    className={styles.ghostButton}
                                    onClick={() => onRemovePackage(pkg.id)}
                                    aria-label={`Remove ${pkg.name}`}
                                >
                                    <X size={16} />
                                </button>
                            </div>
                        ))}
                    </div>
                </section>
            )}

            <section className={styles.section}>
                <div className={styles.sectionHead}>
                    <h3 className={styles.sectionTitle}>CLI Command</h3>
                    <button type="button" className={styles.ghostButton} onClick={onCopyConfigLink}>
                        <Link2 size={14} />
                        Copy Config Link
                    </button>
                </div>
                <div className={styles.cliBar}>
                    <Terminal size={16} className={styles.cliIcon} />
                    <code title={cliCommand}>{cliCommand}</code>
                    <button
                        type="button"
                        className={styles.copyButton}
                        onClick={copyCli}
                        aria-label="Copy CLI command"
                        title="Copy CLI command"
                    >
                        {copied ? <Check size={14} /> : <span>Copy</span>}
                    </button>
                </div>
            </section>

            <section className={styles.section}>
                <div className={styles.sectionHead}>
                    <h3 className={styles.sectionTitle}>Project Structure</h3>
                    <span className={styles.muted}>live preview</span>
                </div>
                <div className={styles.tree}>{renderTree(structure)}</div>
            </section>

            <div className={styles.buttonRow}>
                <button
                    type="button"
                    className={styles.previewButton}
                    onClick={onOpenPreview}
                    disabled={!isValid}
                >
                    <Eye size={16} />
                    Preview Project
                    <span className={styles.buttonHints}><Kbd>{MOD_KEY}E</Kbd></span>
                </button>
                <button
                    type="button"
                    className={styles.generateButton}
                    onClick={onGenerate}
                    disabled={!isValid || config.isGenerating}
                >
                    {config.isGenerating ? (
                        <>
                            <Loader2 size={16} className="spin" />
                            Generating…
                        </>
                    ) : (
                        <>
                            <Download size={16} />
                            Generate Project
                            <span className={styles.buttonHints}><Kbd>{MOD_KEY}↵</Kbd></span>
                        </>
                    )}
                </button>

                {!isValid && <p className={styles.error}>Fix validation errors before generating</p>}
            </div>
        </div>
    );
}
