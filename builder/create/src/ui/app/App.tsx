import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Eye, Settings } from 'lucide-react';
import { toast } from 'sonner';
import { Dialog, DialogContent } from '../../components/dialog/Dialog';
import { ScrollArea } from '../../components/scroll-area/ScrollArea';
import Metric from '../../types/metric';
import Package from '../../types/package';
import ProjectConfig from '../../types/project_config';
import { PubDevPackage } from '../../types/pubspec';
import { useMobile, usePolling } from '../../utils/hooks';
import Constants from '../../utils/Constants';
import Utils from '../../utils/Utility';
import {
    addHistoryEntry,
    buildConfigParams,
    clearHistory,
    configFromHistory,
    copyText,
    hydrateConfigFromParams,
    readHistory,
    removeHistoryEntry,
    type HistoryEntry,
} from '../../utils/share';
import Header from '../header/Header';
import ProjectConfiguration from '../project-configuration/ProjectConfiguration';
import PackageMarketplace from '../package-marketplace/PackageMarketplace';
import ProjectSummary from '../project-summary/ProjectSummary';
import PackageInformation from '../package-information/PackageInformation';
import ProjectPreview from '../project-preview/ProjectPreview';
import HistoryModal from '../history/HistoryModal';
import styles from './app.module.css';

type MobilePanel = 'config' | 'summary' | null;

type MobileAction = {
    key: MobilePanel;
    label: string;
    Icon: React.ComponentType<{ size?: number }>;
};

const mobileActions: MobileAction[] = [
    { key: 'config', label: 'Config', Icon: Settings },
    { key: 'summary', label: 'Preview', Icon: Eye },
];

/** Root workspace: orchestrates config, marketplace, summary and modals. */
export default function App() {
    const [config, setConfig] = useState<ProjectConfig>(ProjectConfig.default());
    const [allPackages, setAllPackages] = useState<Package[]>([]);
    const [history, setHistory] = useState<HistoryEntry[]>([]);
    const [isPreviewOpen, setIsPreviewOpen] = useState(false);
    const [isHistoryOpen, setIsHistoryOpen] = useState(false);
    const [selectedPackageForDetails, setSelectedPackageForDetails] = useState<Package | null>(null);
    const [isPackageModalOpen, setIsPackageModalOpen] = useState(false);
    const [mobilePanel, setMobilePanel] = useState<MobilePanel>(null);

    const searchInputRef = useRef<HTMLInputElement>(null);
    const urlAppliedRef = useRef(false);
    const isMobile = useMobile(900);

    async function fetchMetric(): Promise<Metric> {
        const res = await fetch(`${Constants.BASE_API}/metric`);
        const json = await res.json();
        if (!res.ok) throw new Error('Metric fetch failed');
        return Metric.fromApi(json);
    }

    async function fetchIssuesCount(): Promise<number> {
        try {
            const response = await fetch('https://api.github.com/orgs/jetleaf/repos');
            if (!response.ok) throw new Error(`GitHub API error: ${response.status}`);
            const repos = await response.json();
            if (!Array.isArray(repos)) throw new Error('Invalid response format');

            return repos.reduce((total: number, repo: { open_issues?: number }) =>
                total + (typeof repo.open_issues === 'number' ? repo.open_issues : 0), 0);
        } catch (error) {
            console.error('Failed to fetch issues count:', error);
            return 0;
        }
    }

    const { data: metric, loading: metricLoading, refetch: refetchMetric } = usePolling<Metric>(fetchMetric, 30_000);
    const { data: issues, loading: issuesLoading } = usePolling(fetchIssuesCount, 60_000);

    const packageMetrics = useMemo(() => {
        if (!metric) return {};
        const counts: Record<string, number> = {};
        metric.generated.forEach(generated => {
            generated.packages.forEach(id => {
                counts[id] = (counts[id] ?? 0) + 1;
            });
        });
        return counts;
    }, [metric]);

    useEffect(() => {
        const fetchDevTool = async () => {
            try {
                const cached = localStorage.getItem(Constants.DEV_TOOL_CACHE_KEY);
                let pkg: PubDevPackage;

                if (cached) {
                    const { data } = JSON.parse(cached) as { timestamp: number; data: PubDevPackage };
                    pkg = data;
                } else {
                    const res = await fetch(`${Constants.BASE_API}/packages/jetleaf_tools`);
                    pkg = await res.json();
                    localStorage.setItem(
                        Constants.DEV_TOOL_CACHE_KEY,
                        JSON.stringify({ timestamp: Date.now(), data: pkg }),
                    );
                }

                setConfig(prev => prev.cloneWith({ devtool: pkg }));
            } catch (err) {
                console.error('Failed to fetch Jetleaf package', err);
            }
        };

        fetchDevTool();
    }, []);

    const validationErrors = useMemo(() => {
        const errors = Utils.validateProjectConfig(config);
        return errors.reduce((acc, error) => {
            acc[error.field] = error.message;
            return acc;
        }, {} as Record<string, string>);
    }, [config]);

    const isValid = Object.keys(validationErrors).length === 0 && config.projectName.trim() !== '';

    const handlePackagesLoaded = useCallback((packages: Package[]) => setAllPackages(packages), []);

    useEffect(() => {
        setHistory(readHistory());
    }, []);

    /** Removes query params after they've been read, so the address bar stays clean. */
    const cleanUrl = () => {
        if (!window.location.search) return;
        window.history.replaceState(null, '', `${window.location.pathname}${window.location.hash}`);
    };

    useEffect(() => {
        if (urlAppliedRef.current) return;

        const params = new URLSearchParams(window.location.search);
        if ([...params.keys()].length === 0) {
            urlAppliedRef.current = true;
            cleanUrl();
            return;
        }
        if (params.has('deps') && allPackages.length === 0) return;

        urlAppliedRef.current = true;
        setConfig(prev => hydrateConfigFromParams(prev, params, allPackages));
        cleanUrl();
    }, [allPackages]);

    const copyConfigLink = useCallback(async () => {
        const search = buildConfigParams(config).toString();
        const ok = await copyText(`${window.location.origin}${window.location.pathname}?${search}`);
        toast[ok ? 'success' : 'error'](ok ? 'Config link copied' : 'Could not copy config link');
    }, [config]);

    const handleTogglePackage = (pkg: Package) => {
        setConfig(prev => {
            const isSelected = prev.selectedPackages.some(item => item.id === pkg.id);
            return prev.cloneWith({
                selectedPackages: isSelected
                    ? prev.selectedPackages.filter(item => item.id !== pkg.id)
                    : [...prev.selectedPackages, pkg],
            });
        });
    };

    const handleRemovePackage = (id: string) => {
        setConfig(prev => prev.cloneWith({
            selectedPackages: prev.selectedPackages.filter(pkg => pkg.id !== id),
        }));
    };

    const handleShowPackageDetails = (pkg: Package) => {
        setSelectedPackageForDetails(pkg);
        setIsPackageModalOpen(true);
    };

    const handleGenerate = async () => {
        if (!isValid || config.isGenerating) return;
        setConfig(current => current.cloneWith({ isGenerating: true }));

        try {
            await fetch(`${Constants.BASE_API}/metric/update`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    name: config.projectId,
                    description: config.description,
                    jetleaf: config.version.version,
                    packages: config.selectedPackages.map(pkg => pkg.id),
                }),
            });

            Utils.downloadProject(config);
            setHistory(addHistoryEntry(config));
            await refetchMetric();
            setConfig(ProjectConfig.default().cloneWith({ version: config.version }));

            toast.success('Project generated successfully!', {
                description: `${config.projectName} is ready to download.`,
            });
        } catch {
            toast.error('Failed to generate project', {
                description: 'Please try again or contact support.',
            });
        } finally {
            setConfig(current => current.cloneWith({ isGenerating: false }));
        }
    };

    const handleRestoreHistory = (entry: HistoryEntry) => {
        setConfig(configFromHistory(entry, allPackages));
        setIsHistoryOpen(false);
        toast.success(`Restored ${entry.name}`);
    };

    const handleDownloadAgain = async (entry: HistoryEntry) => {
        await Utils.downloadProject(configFromHistory(entry, allPackages));
        toast.success(`Downloading ${entry.name} again`);
    };

    const handleRemoveHistory = (id: string) => setHistory(removeHistoryEntry(id));
    const handleClearHistory = () => {
        setHistory(clearHistory());
        toast.success('History cleared');
    };

    /** Global shortcuts: search, generate, preview, config link, close. */
    useEffect(() => {
        const isTyping = (target: EventTarget | null) =>
            target instanceof HTMLElement &&
            (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.isContentEditable);

        const onKeyDown = (event: KeyboardEvent) => {
            const mod = event.metaKey || event.ctrlKey;
            const key = event.key.toLowerCase();

            if (key === '/' && !mod && !isTyping(event.target)) {
                event.preventDefault();
                searchInputRef.current?.focus();
                searchInputRef.current?.select();
                return;
            }

            if (mod && key === 'k') {
                event.preventDefault();
                searchInputRef.current?.focus();
                searchInputRef.current?.select();
                return;
            }

            if (mod && key === 'enter' && isValid && !isPreviewOpen && !isHistoryOpen) {
                event.preventDefault();
                void handleGenerate();
                return;
            }

            if (mod && key === 'e') {
                event.preventDefault();
                setIsPreviewOpen(true);
                return;
            }

            if (mod && key === 'l') {
                event.preventDefault();
                void copyConfigLink();
                return;
            }

            if (event.key === 'Escape') {
                setIsHistoryOpen(false);
                setIsPreviewOpen(false);
                setIsPackageModalOpen(false);
            }
        };

        window.addEventListener('keydown', onKeyDown);
        return () => window.removeEventListener('keydown', onKeyDown);
    }, [isValid, isPreviewOpen, isHistoryOpen, handleGenerate, copyConfigLink]);

    return (
        <div className={styles.canvas}>
            <Header
                selectedPackagesCount={config.selectedPackages.length}
                metric={metric}
                metricLoading={metricLoading}
                issues={issues}
                issuesLoading={issuesLoading}
                onRemovePackage={handleRemovePackage}
                config={config}
                onOpenHistory={() => setIsHistoryOpen(true)}
                onCopyConfigLink={copyConfigLink}
            />

            <main className={styles.workspace}>
                {!isMobile && (
                    <div className={styles.panel} data-design="config" data-mobile={isMobile}>
                        <ProjectConfiguration
                            config={config}
                            onConfigChange={setConfig}
                            errors={validationErrors}
                        />
                    </div>
                )}

                <div className={styles.panel} data-design="market" data-mobile={isMobile}>
                    <PackageMarketplace
                        selectedPackages={config.selectedPackages}
                        onTogglePackage={handleTogglePackage}
                        onShowPackageDetails={handleShowPackageDetails}
                        packageMetrics={packageMetrics}
                        searchInputRef={searchInputRef}
                        onPackagesLoaded={handlePackagesLoaded}
                    />
                </div>

                {!isMobile && (
                    <div className={styles.panel} data-design="summary" data-mobile={isMobile}>
                        <ProjectSummary
                            config={config}
                            onRemovePackage={handleRemovePackage}
                            onGenerate={handleGenerate}
                            isValid={isValid}
                            onOpenPreview={() => setIsPreviewOpen(true)}
                            onCopyConfigLink={copyConfigLink}
                        />
                    </div>
                )}
            </main>

            <PackageInformation
                package={selectedPackageForDetails}
                isOpen={isPackageModalOpen}
                onClose={() => setIsPackageModalOpen(false)}
                isSelected={selectedPackageForDetails
                    ? config.selectedPackages.some(pkg => pkg.id === selectedPackageForDetails.id)
                    : false}
                onToggle={() => {
                    if (selectedPackageForDetails) handleTogglePackage(selectedPackageForDetails);
                }}
            />

            <ProjectPreview config={config} isOpen={isPreviewOpen} onClose={() => setIsPreviewOpen(false)} />

            <HistoryModal
                isOpen={isHistoryOpen}
                onClose={() => setIsHistoryOpen(false)}
                entries={history}
                onRestore={handleRestoreHistory}
                onDownloadAgain={handleDownloadAgain}
                onRemove={handleRemoveHistory}
                onClear={handleClearHistory}
            />

            <AnimatePresence>
                {isMobile && mobilePanel && (
                    <Dialog open onOpenChange={() => setMobilePanel(null)}>
                        <DialogContent className={styles.mobileSheet} hideCloseButton>
                            <motion.div
                                initial={{ y: '100%' }}
                                animate={{ y: 0 }}
                                exit={{ y: '100%' }}
                                transition={{ type: 'spring', damping: 25, stiffness: 300 }}
                                className={styles.sheetBody}
                                drag="y"
                                dragConstraints={{ top: 0 }}
                                onDragEnd={(_, info) => {
                                    if (info.offset.y > 120) setMobilePanel(null);
                                }}
                            >
                                {mobilePanel === 'config' && (
                                    <ProjectConfiguration
                                        config={config}
                                        onConfigChange={setConfig}
                                        errors={validationErrors}
                                    />
                                )}
                                {mobilePanel === 'summary' && (
                                    <ProjectSummary
                                        config={config}
                                        onRemovePackage={handleRemovePackage}
                                        onGenerate={handleGenerate}
                                        isValid={isValid}
                                        onOpenPreview={() => setIsPreviewOpen(true)}
                                        onCopyConfigLink={copyConfigLink}
                                    />
                                )}
                            </motion.div>
                        </DialogContent>
                    </Dialog>
                )}
            </AnimatePresence>

            {isMobile && (
                <div className={styles.mobileDock}>
                    {mobileActions.map(({ key, label, Icon }) => (
                        <button
                            key={key}
                            type="button"
                            className={styles.mobileDockButton}
                            onClick={() => setMobilePanel(key)}
                        >
                            <Icon size={16} />
                            {label}
                        </button>
                    ))}
                </div>
            )}
        </div>
    );
}
