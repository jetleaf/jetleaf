import { JSX, useEffect, useMemo, useRef, useState } from 'react';
import { AlertCircle, Check, Clock, Info, Search } from 'lucide-react';
import { Input } from '../../components/input/Input';
import { Kbd } from '../../components/kbd/Kbd';
import Package from '../../types/package';
import PackageGroup from '../../types/package_group';
import { PubDevPackage } from '../../types/pubspec';
import Utils from '../../utils/Utility';
import Constants from '../../utils/Constants';
import styles from './package-marketplace.module.css';

interface PackageMarketplaceProps {
    selectedPackages: Package[];
    onTogglePackage: (pkg: Package) => void;
    onShowPackageDetails: (pkg: Package) => void;
    packageMetrics: Record<string, number>;
    searchInputRef?: React.RefObject<HTMLInputElement>;
    onPackagesLoaded?: (packages: Package[]) => void;
}

/** Searchable, keyboard-navigable package marketplace. */
export default function PackageMarketplace({
    selectedPackages,
    onTogglePackage,
    onShowPackageDetails,
    packageMetrics,
    searchInputRef,
    onPackagesLoaded,
}: PackageMarketplaceProps) {
    const selectedPackageIds = selectedPackages.map(pkg => pkg.id);
    const [searchQuery, setSearchQuery] = useState('');
    const [selectedCategory, setSelectedCategory] = useState('All');
    const [groups, setGroups] = useState<PackageGroup[]>([]);
    const [loading, setLoading] = useState(true);
    const [highlightedIndex, setHighlightedIndex] = useState(-1);

    const onPackagesLoadedRef = useRef(onPackagesLoaded);
    useEffect(() => {
        onPackagesLoadedRef.current = onPackagesLoaded;
    }, [onPackagesLoaded]);

    useEffect(() => {
        if (groups.length === 0) return;
        onPackagesLoadedRef.current?.(groups.flatMap(group => group.packages));
    }, [groups]);

    useEffect(() => {
        setHighlightedIndex(-1);
    }, [searchQuery, selectedCategory]);

    const topPackages = useMemo(() => {
        const metrics = Object.values(packageMetrics);
        if (metrics.length === 0) return new Set<string>();
        const maxCount = Math.max(...metrics);
        return new Set(
            Object.entries(packageMetrics)
                .filter(([, count]) => count === maxCount)
                .map(([id]) => id),
        );
    }, [packageMetrics]);

    const fetchGroups = async () => {
        setLoading(true);
        try {
            // Network first: a browser refresh must pick up newly published
            // packages (e.g. jetleaf_security) instead of replaying old cache.
            const res = await fetch(`${Constants.BASE_API}/packages`);
            if (!res.ok) throw new Error(`Package fetch failed: ${res.status}`);

            const json: { group: string; packages: PubDevPackage[] }[] = await res.json();
            const transformed = json.map(group => PackageGroup.fromApi(group));
            setGroups(transformed);

            localStorage.setItem(
                Constants.PACKAGES_CACHE_KEY,
                JSON.stringify({ timestamp: Date.now(), data: transformed }),
            );
        } catch (err) {
            console.error('Failed to fetch packages:', err);

            // Offline fallback only — never used while the API is reachable.
            const cached = localStorage.getItem(Constants.PACKAGES_CACHE_KEY);
            if (cached) {
                try {
                    const { data } = JSON.parse(cached);
                    if (Array.isArray(data)) {
                        setGroups(data.map((group: unknown) => PackageGroup.fromCache(group)));
                    }
                } catch {
                    localStorage.removeItem(Constants.PACKAGES_CACHE_KEY);
                }
            }
        } finally {
            setLoading(false);
        }
    };

    useEffect(() => {
        fetchGroups();
    }, []);

    const categories = useMemo(() => ['All', ...groups.map(group => group.name)], [groups]);

    const filteredPackages = useMemo(() => groups
        .flatMap(group => group.packages)
        .filter(pkg => {
            const matchesSearch =
                pkg.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
                pkg.description.toLowerCase().includes(searchQuery.toLowerCase()) ||
                pkg.shortDescription.toLowerCase().includes(searchQuery.toLowerCase());
            const matchesCategory = selectedCategory === 'All' || pkg.category === selectedCategory;
            return matchesSearch && matchesCategory;
        }), [groups, searchQuery, selectedCategory]);

    useEffect(() => {
        if (highlightedIndex < 0) return;
        const pkg = filteredPackages[highlightedIndex];
        if (pkg) document.getElementById(`package-card-${pkg.id}`)?.scrollIntoView({ block: 'nearest' });
    }, [highlightedIndex, filteredPackages]);

    const handleSearchKeyDown = (event: React.KeyboardEvent<HTMLInputElement>) => {
        const total = filteredPackages.length;

        if (event.key === 'ArrowDown') {
            event.preventDefault();
            if (total > 0) setHighlightedIndex(index => (index + 1) % total);
        } else if (event.key === 'ArrowUp') {
            event.preventDefault();
            if (total > 0) setHighlightedIndex(index => (index <= 0 ? total - 1 : index - 1));
        } else if (event.key === 'Enter') {
            const pkg = filteredPackages[highlightedIndex];
            if (pkg) {
                event.preventDefault();
                onTogglePackage(pkg);
            }
        } else if (event.key === 'Escape') {
            setHighlightedIndex(-1);
            (event.target as HTMLInputElement).blur();
        }
    };

    const displayPackages = (): JSX.Element => {
        if (loading) {
            return (
                <div className={styles.grid}>
                    {Array.from({ length: 6 }).map((_, i) => <PackageCardSkeleton key={i} />)}
                </div>
            );
        }

        if (groups.length === 0) {
            return <PackageFetchError onRefresh={() => fetchGroups()} />;
        }

        if (filteredPackages.length === 0) {
            return (
                <div className={styles.empty}>
                    <p className={styles.emptyTitle}>No packages found</p>
                    <p className={styles.muted}>Try adjusting your search or filters</p>
                </div>
            );
        }

        return (
            <div className={styles.grid}>
                {filteredPackages.map((pkg, index) => (
                    <PackageCard
                        key={pkg.id}
                        package={pkg}
                        isSelected={selectedPackageIds.includes(pkg.id)}
                        isHighlighted={highlightedIndex === index}
                        onToggle={() => onTogglePackage(pkg)}
                        onShowDetails={() => onShowPackageDetails(pkg)}
                        metricCount={packageMetrics[pkg.id] ?? 0}
                        isTop={topPackages.has(pkg.id)}
                    />
                ))}
            </div>
        );
    };

    return (
        <div className={styles.root}>
            <h2 className={styles.title}>Package Marketplace</h2>

            <div className={styles.search}>
                <Search size={16} className={styles.searchIcon} />
                <Input
                    ref={searchInputRef}
                    type="text"
                    placeholder="Search packages…"
                    value={searchQuery}
                    onChange={event => setSearchQuery(event.target.value)}
                    onKeyDown={handleSearchKeyDown}
                    className={styles.searchInput}
                    aria-label="Search packages"
                />
                <span className={styles.searchKey}><Kbd>/</Kbd></span>
            </div>

            <div className={styles.filters}>
                {categories.map(category => (
                    <button
                        key={category}
                        type="button"
                        className={`${styles.filterChip} ${selectedCategory === category ? styles.filterActive : ''}`}
                        onClick={() => setSelectedCategory(category)}
                    >
                        {category}
                    </button>
                ))}
            </div>

            <div className={styles.metaRow}>
                <span className={styles.muted}>
                    {loading
                        ? 'Loading packages…'
                        : groups.length === 0
                            ? 'Failed to load packages'
                            : `Showing ${filteredPackages.length} ${filteredPackages.length === 1 ? 'package' : 'packages'}`}
                </span>
                {!loading && filteredPackages.length > 0 && (
                    <span className={styles.hint}>
                        <Kbd>↑</Kbd><Kbd>↓</Kbd> navigate <Kbd>↵</Kbd> toggle
                    </span>
                )}
            </div>

            {displayPackages()}
        </div>
    );
}

interface PackageCardProps {
    package: Package;
    isSelected: boolean;
    isHighlighted?: boolean;
    onToggle: () => void;
    onShowDetails: () => void;
    metricCount?: number;
    isTop?: boolean;
}

/** A selectable package card with long-press details. */
function PackageCard(card: PackageCardProps) {
    const timerRef = useRef<number | null>(null);
    const autoHideRef = useRef<number | null>(null);
    const [tooltipVisible, setTooltipVisible] = useState(false);

    const handlePressStart = () => {
        timerRef.current = window.setTimeout(() => card.onShowDetails(), 800);
    };

    const handlePressEnd = () => {
        if (timerRef.current) {
            clearTimeout(timerRef.current);
            timerRef.current = null;
        }
    };

    const handleClick = () => card.onToggle();

    const toggleTooltip = (event: React.MouseEvent) => {
        event.stopPropagation();
        setTooltipVisible(true);
        if (autoHideRef.current) clearTimeout(autoHideRef.current);
        autoHideRef.current = window.setTimeout(() => setTooltipVisible(false), 2000);
    };

    useEffect(() => () => {
        if (timerRef.current) clearTimeout(timerRef.current);
        if (autoHideRef.current) clearTimeout(autoHideRef.current);
    }, []);

    return (
        <div
            id={`package-card-${card.package.id}`}
            className={`${styles.card} ${card.isSelected ? styles.cardSelected : ''} ${card.isHighlighted ? styles.cardHighlighted : ''}`}
            role="button"
            tabIndex={0}
            aria-pressed={card.isSelected}
            onClick={handleClick}
            onKeyDown={event => {
                if (event.key === 'Enter' || event.key === ' ') {
                    event.preventDefault();
                    handleClick();
                }
            }}
            onMouseDown={handlePressStart}
            onMouseUp={handlePressEnd}
            onMouseLeave={handlePressEnd}
            onTouchStart={handlePressStart}
            onTouchEnd={handlePressEnd}
        >
            <div className={styles.infoWrap}>
                <Info size={16} className={styles.infoIcon} onClick={toggleTooltip} />
                {tooltipVisible && <div className={styles.infoTooltip}>Tap to select, hold to view details</div>}
            </div>

            <div className={styles.cardHeader}>
                <h3 className={styles.cardName}>{card.package.name}</h3>
                <div className={styles.cardMeta}>
                    <span>{card.package.version}</span>
                    <span className={styles.metaItem}>
                        <Clock size={12} />
                        {Utils.formatRelativeTime(card.package.lastUpdated)}
                    </span>
                </div>
            </div>

            <p className={styles.cardDescription}>{card.package.shortDescription}</p>

            <div className={styles.cardFooter}>
                <span>
                    {card.metricCount
                        ? `Used in ${Utils.formatNumber(card.metricCount)} ${card.metricCount === 1 ? 'project' : 'projects'}`
                        : 'No usage yet'}
                </span>
                <span className={styles.footerRight}>
                    {card.isTop && <span className={styles.topBadge}>Most Used</span>}
                    {card.isSelected && (
                        <span className={styles.checkBadge} aria-label="Selected">
                            <Check size={12} strokeWidth={3} />
                        </span>
                    )}
                </span>
            </div>
        </div>
    );
}

/** Loading placeholder for a package card. */
function PackageCardSkeleton() {
    return (
        <div className={styles.skeleton}>
            <span className={styles.skeletonTitle} />
            <span className={styles.skeletonMeta} />
            <span className={styles.skeletonLine} />
            <span className={styles.skeletonLineShort} />
        </div>
    );
}

/** Fetch failure state with retry. */
function PackageFetchError({ onRefresh }: { onRefresh: () => void }) {
    return (
        <div className={`${styles.errorBox} ${styles.errorCentered}`}>
            <div className={styles.errorHeading}>
                <AlertCircle size={18} />
                <span>Unable to load packages</span>
            </div>
            <p className={styles.errorText}>
                Failed to fetch package data. Please check your connection and try again.
            </p>
            <button type="button" className={styles.retryButton} onClick={onRefresh}>
                Retry Loading Packages
            </button>
        </div>
    );
}
