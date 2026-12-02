import { JSX, useEffect, useRef, useState } from 'react';
import { useTheme } from 'next-themes';
import { toast } from 'sonner';
import {
    ChevronDown, ChevronRight, Copy, Download as DownloadIcon, File, Folder,
    Menu, Terminal, X,
} from 'lucide-react';
import { Dialog, DialogContent } from '../../components/dialog/Dialog';
import { Kbd } from '../../components/kbd/Kbd';
import { ScrollArea } from '../../components/scroll-area/ScrollArea';
import ProjectConfig, { ProjectStructure } from '../../types/project_config';
import { useShiki } from '../../utils/hooks';
import Utils from '../../utils/Utility';
import { buildCliCommand, copyText } from '../../utils/share';
import styles from './project-preview.module.css';

interface ProjectPreviewProps {
    config: ProjectConfig;
    isOpen: boolean;
    onClose: () => void;
}

/** Full-screen, theme-synced IDE preview of the generated project. */
export default function ProjectPreview({ config, isOpen, onClose }: ProjectPreviewProps) {
    const [selectedFile, setSelectedFile] = useState<ProjectStructure | null>(null);
    const [tabs, setTabs] = useState<ProjectStructure[]>([]);
    const [activeTab, setActiveTab] = useState<ProjectStructure | null>(null);
    const [isLeftPanelOpen, setIsLeftPanelOpen] = useState(true);
    const [expandedFolders, setExpandedFolders] = useState<Record<string, boolean>>({});
    const [isMobile, setIsMobile] = useState(false);
    const [hoveredCloseTab, setHoveredCloseTab] = useState<string | null>(null);

    const tabsRef = useRef<HTMLDivElement>(null);
    const { resolvedTheme } = useTheme();
    const isDark = resolvedTheme === 'dark';
    const structure = config.buildStructure();

    useEffect(() => {
        const update = () => {
            const mobile = window.innerWidth < 900;
            setIsMobile(mobile);
            setIsLeftPanelOpen(!mobile);
        };
        update();
        window.addEventListener('resize', update);
        return () => window.removeEventListener('resize', update);
    }, []);

    const resolveLang = () => {
        if (!selectedFile?.name) return 'text';
        const name = selectedFile.name.toLowerCase();
        if (name === 'dockerfile') return 'docker';
        if (name === '.gitignore' || name === 'gitignore') return 'text';
        if (name === '.env' || name === 'env') return 'text';

        const ext = name.split('.').pop() || 'text';
        const langMap: Record<string, string> = {
            dockerfile: 'docker',
            yml: 'yaml',
            yaml: 'yaml',
            json: 'json',
            js: 'javascript',
            ts: 'typescript',
            gitignore: 'text',
            env: 'text',
        };
        const unsupported = new Set(['gitignore', 'dockerfile', 'env', 'properties', 'cfg']);
        return unsupported.has(langMap[ext] || ext) ? 'text' : (langMap[ext] || ext);
    };

    const highlightedCode = useShiki(
        selectedFile?.content || '',
        resolveLang(),
        isDark ? 'vitesse-dark' : 'github-light',
        selectedFile ? `${selectedFile.type}:${selectedFile.name}` : undefined,
    );

    // Folders start expanded (`expandedFolders[path] ?? true`), so the first
    // tap must flip that implicit true to false instead of toggling `undefined`.
    const toggleFolder = (path: string) =>
        setExpandedFolders(prev => ({ ...prev, [path]: !(prev[path] ?? true) }));

    const openFile = (file: ProjectStructure) => {
        setSelectedFile(file);
        setTabs(prev => prev.some(tab => tab.name === file.name && tab.type === file.type) ? prev : [...prev, file]);
        setActiveTab(file);

        window.setTimeout(() => {
            const element = tabsRef.current?.querySelector(`[id="tab-${file.name}"]`);
            if (element) (element as HTMLElement).scrollIntoView({ behavior: 'smooth', inline: 'nearest' });
        }, 0);
    };

    const closeTab = (file: ProjectStructure) => {
        setTabs(prev => prev.filter(tab => !(tab.name === file.name && tab.type === file.type)));
        window.setTimeout(() => {
            setActiveTab(prevActive => {
                if (!prevActive) return null;
                if (prevActive.name === file.name && prevActive.type === file.type) {
                    const remaining = tabs.filter(tab => !(tab.name === file.name && tab.type === file.type));
                    const next = remaining[remaining.length - 1] || null;
                    setSelectedFile(next);
                    return next;
                }
                return prevActive;
            });
        }, 0);
    };

    const iconFor = (node: ProjectStructure) => {
        for (const key in Utils.FILE_ICONS) {
            if (node.name.endsWith(key) || node.name === key) return Utils.FILE_ICONS[key];
        }
        return node.type === 'folder' ? <Folder size={16} /> : <File size={16} />;
    };

    const renderTree = (node: ProjectStructure, level = 0, parentPath = ''): JSX.Element => {
        const nodePath = parentPath ? `${parentPath}/${node.name}` : node.name;
        const isFolder = node.type === 'folder';
        const isExpanded = expandedFolders[nodePath] ?? true;
        const isSelected = selectedFile?.name === node.name && selectedFile?.type === node.type;

        return (
            <div key={nodePath}>
                <div
                    className={`${styles.treeRow} ${isSelected ? styles.treeRowSelected : ''}`}
                    style={{ paddingLeft: 8 + level * 13 }}
                    onClick={() => (isFolder ? toggleFolder(nodePath) : openFile(node))}
                    role="button"
                    tabIndex={0}
                    onKeyDown={event => {
                        if (event.key === 'Enter' || event.key === ' ') {
                            event.preventDefault();
                            isFolder ? toggleFolder(nodePath) : openFile(node);
                        }
                    }}
                >
                    {isFolder && (isExpanded
                        ? <ChevronDown size={14} />
                        : <ChevronRight size={14} />)}
                    {iconFor(node)}
                    <span className={styles.treeLabel}>{node.name}</span>
                </div>
                {isFolder && isExpanded && node.children?.map(child => renderTree(child, level + 1, nodePath))}
            </div>
        );
    };

    const copyFileContents = async () => {
        if (!selectedFile) {
            toast.info('Select a file to copy its contents');
            return;
        }
        const ok = await copyText(selectedFile.content ?? '');
        toast[ok ? 'success' : 'error'](ok ? `${selectedFile.name} copied` : 'Could not copy file contents');
    };

    const copyCli = async () => {
        const ok = await copyText(buildCliCommand(config));
        toast[ok ? 'success' : 'error'](ok ? 'CLI command copied' : 'Could not copy the CLI command');
    };

    const downloadZip = async () => {
        await Utils.downloadProject(config);
        toast.success('Project download started');
    };

    return (
        <Dialog open={isOpen} onOpenChange={open => { if (!open) onClose(); }}>
            <DialogContent className={styles.shell} hideCloseButton>
                <div className={styles.header}>
                    <div className={styles.brand}>
                        <img src="logo.png" alt="Jetleaf" width={20} height={20} />
                        <span>Jetleaf Project Preview</span>
                    </div>

                    <div className={styles.actions}>
                        <button type="button" className={styles.action} onClick={copyFileContents} disabled={!selectedFile}>
                            <Copy size={14} />
                            Copy File Contents
                        </button>
                        <button type="button" className={styles.action} onClick={copyCli}>
                            <Terminal size={14} />
                            Copy jl command
                        </button>
                        <button type="button" className={styles.action} onClick={downloadZip}>
                            <DownloadIcon size={14} />
                            Download ZIP
                        </button>
                        <button type="button" className={styles.close} onClick={onClose} title="Close preview" aria-label="Close preview">
                            <X size={16} />
                        </button>
                        <Kbd>Esc</Kbd>
                    </div>
                </div>

                <div className={styles.body}>
                    {isMobile && isLeftPanelOpen && (
                        <div className={styles.backdrop} onClick={() => setIsLeftPanelOpen(false)} />
                    )}

                    <div className={`${styles.sidebar} ${isLeftPanelOpen ? '' : styles.sidebarCollapsed}`}>
                        <div className={styles.sidebarTitle}>Explorer</div>
                        <ScrollArea className={styles.tree}>
                            {renderTree(structure)}
                        </ScrollArea>
                    </div>

                    <div className={styles.main}>
                        <div ref={tabsRef} className={styles.tabs}>
                            {isMobile && (
                                <Menu className={styles.menu} size={16} onClick={() => setIsLeftPanelOpen(true)} />
                            )}
                            <div className={styles.tabsScroll}>
                                {tabs.map(tab => {
                                    const isActive = activeTab?.name === tab.name && activeTab?.type === tab.type;
                                    const isHover = hoveredCloseTab === tab.name;
                                    return (
                                        <div
                                            key={`${tab.name}-${tab.type}`}
                                            id={`tab-${tab.name}`}
                                            className={`${styles.tab} ${isActive ? styles.tabActive : ''}`}
                                            onClick={() => { setActiveTab(tab); setSelectedFile(tab); }}
                                            role="tab"
                                            aria-selected={isActive}
                                        >
                                            <span className={styles.tabIcon}>{iconFor(tab)}</span>
                                            <span className={styles.tabName}>{tab.name}</span>
                                            <span
                                                className={styles.tabClose}
                                                role="button"
                                                aria-label={`Close ${tab.name}`}
                                                onClick={event => { event.stopPropagation(); closeTab(tab); }}
                                                onMouseEnter={() => setHoveredCloseTab(tab.name)}
                                                onMouseLeave={() => setHoveredCloseTab(null)}
                                                style={{ background: isHover ? 'var(--surface-hover)' : 'transparent' }}
                                            >
                                                <X size={12} />
                                            </span>
                                        </div>
                                    );
                                })}
                            </div>
                        </div>

                        <div className={styles.editor}>
                            {!selectedFile
                                ? <div className={styles.editorEmpty}>Select a file in the explorer to preview its contents.</div>
                                : highlightedCode
                                    ? <div dangerouslySetInnerHTML={{ __html: highlightedCode }} />
                                    : <pre className={styles.editorPlain}>{selectedFile.content ?? ''}</pre>}
                        </div>
                    </div>
                </div>

                <div className={styles.footer}>
                    <strong>Jetleaf</strong>
                    <span>•</span>
                    <span>{activeTab?.name || selectedFile?.name || 'Idle'}</span>
                    <span className={styles.footerTheme}>{isDark ? 'Dark' : 'Light'} theme</span>
                </div>
            </DialogContent>
        </Dialog>
    );
}
