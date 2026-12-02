import { JSX, useEffect, useRef, useState } from 'react';
import { AlertCircle, Check } from 'lucide-react';
import semver from 'semver';
import { Input } from '../../components/input/Input';
import { Label } from '../../components/label/Label';
import { Textarea } from '../../components/textarea/Textarea';
import ProjectConfig, { JetleafVersion, ResourceFileExtension } from '../../types/project_config';
import { PubDevPackage } from '../../types/pubspec';
import Constants from '../../utils/Constants';
import Utils from '../../utils/Utility';
import styles from './project-configuration.module.css';

interface ProjectConfigurationProps {
    config: ProjectConfig;
    onConfigChange: (config: ProjectConfig) => void;
    errors: Record<string, string>;
}

/** Project form: identity, versions, option check-chips and resource format. */
export default function ProjectConfiguration({ config, onConfigChange, errors }: ProjectConfigurationProps) {
    const [jetleafVersions, setJetleafVersions] = useState<JetleafVersion[]>([]);
    const [isLoading, setIsLoading] = useState(true);
    const configRef = useRef(config);

    useEffect(() => {
        configRef.current = config;
    }, [config]);

    const fetchPackage = async () => {
        try {
            setIsLoading(true);

            const cached = localStorage.getItem(Constants.MAIN_CACHE_KEY);
            let pkg: PubDevPackage;

            try {
                const res = await fetch(`${Constants.BASE_API}/packages/main`);
                pkg = await res.json();
                localStorage.setItem(Constants.MAIN_CACHE_KEY, JSON.stringify({ timestamp: Date.now(), data: pkg }));
            } catch (_) {
                if (cached) {
                    const { data } = JSON.parse(cached) as { timestamp: number; data: PubDevPackage };
                    pkg = data;
                } else {
                    const res = await fetch(`${Constants.BASE_API}/packages/main`);
                    pkg = await res.json();
                    localStorage.setItem(Constants.MAIN_CACHE_KEY, JSON.stringify({ timestamp: Date.now(), data: pkg }));
                }
            }

            const versions: JetleafVersion[] = [{
                version: pkg.latest.version,
                dartSdk: pkg.latest.pubspec.environment?.sdk || '',
                pkgVersion: pkg.latest,
            }];

            setJetleafVersions(versions);

            if (!configRef.current.version?.version || !configRef.current.version.dartSdk) {
                const latest = pkg.latest;
                onConfigChange(configRef.current.cloneWith({
                    version: {
                        version: latest.version,
                        dartSdk: semver.minVersion(latest.pubspec.environment?.sdk || '')?.version || '',
                        pkgVersion: latest,
                    },
                }));
            }
        } catch (err) {
            console.error('Failed to fetch Jetleaf package', err);
        } finally {
            setIsLoading(false);
        }
    };

    useEffect(() => {
        fetchPackage();
    }, []);

    const handleChange = (field: keyof ProjectConfig, value: unknown) => {
        let updated = configRef.current.cloneWith({ [field]: value });
        if (field === 'projectName' && typeof value === 'string') {
            updated = updated.cloneWith({ projectId: Utils.generateProjectId(value) });
        }
        onConfigChange(updated);
    };

    const displayVersion = (): JSX.Element => {
        if (isLoading) {
            return (
                <div className={styles.versionList}>
                    {Array.from({ length: 6 }).map((_, i) => <VersionChipSkeleton key={i} />)}
                </div>
            );
        }

        if (jetleafVersions.length === 0) {
            return <JetleafVersionError onRefresh={() => fetchPackage()} />;
        }

        return (
            <div className={styles.versionList}>
                {jetleafVersions.map(version => (
                    <VersionChip
                        key={version.version}
                        version={version}
                        isSelected={version.version === config.version.version}
                        onClick={() => {
                            let dartVersion = config.version?.dartSdk || '';
                            if (!semver.satisfies(semver.minVersion(dartVersion)?.version || '', version.dartSdk)) {
                                dartVersion = semver.minVersion(version.dartSdk)?.version || '';
                            }
                            onConfigChange(config.cloneWith({
                                version: { ...version, dartSdk: dartVersion },
                            }));
                        }}
                    />
                ))}
            </div>
        );
    };

    const optionChips = [
        { key: 'includeExamples', label: 'Include Example Code' },
        { key: 'generateDockerfile', label: 'Generate Dockerfile' },
        { key: 'addAnalysisOptions', label: 'Add analysis options' },
        { key: 'addGitIgnore', label: 'Add .gitignore' },
    ];

    const resourceFormats: { label: string; value: ResourceFileExtension }[] = [
        { label: 'YAML', value: ResourceFileExtension.YAML },
        { label: 'Properties', value: ResourceFileExtension.PROPERTIES },
        { label: 'JSON', value: ResourceFileExtension.JSON },
    ];

    return (
        <div className={styles.root}>
            <h2 className={styles.title}>Project Configuration</h2>

            <div className={styles.fieldGroup}>
                <Label htmlFor="projectName" className={styles.fieldLabel}>Project Name *</Label>
                <Input
                    id="projectName"
                    value={config.projectName}
                    onChange={event => onConfigChange(config.cloneWith({
                        projectName: event.target.value,
                        projectId: Utils.generateProjectId(event.target.value),
                    }))}
                    aria-invalid={Boolean(errors.projectName)}
                />
                {(errors.projectName || errors.projectId) && (
                    <p className={styles.error}>{errors.projectName || errors.projectId}</p>
                )}
            </div>

            <div className={styles.fieldGroup}>
                <Label htmlFor="description" className={styles.fieldLabel}>Description</Label>
                <Textarea
                    id="description"
                    placeholder="A brief description of your project"
                    value={config.description}
                    onChange={event => handleChange('description', event.target.value)}
                    rows={3}
                />
            </div>

            <div className={styles.fieldGroup}>
                <Label className={styles.fieldLabel}>Jetleaf and Dart SDK Version</Label>
                {displayVersion()}
                {errors.version && <p className={styles.error}>{errors.version}</p>}
            </div>

            <div className={styles.divider}>
                <h3 className={styles.sectionTitle}>Additional Options</h3>
                <div className={styles.chipRow}>
                    {optionChips.map(({ key, label }) => {
                        const checked = Boolean((config as unknown as Record<string, boolean>)[key]);
                        return (
                            <button
                                key={key}
                                id={key}
                                type="button"
                                role="checkbox"
                                aria-checked={checked}
                                className={`${styles.checkChip} ${checked ? styles.checkChipChecked : ''}`}
                                onClick={() => handleChange(key as keyof ProjectConfig, !checked)}
                            >
                                <span className={styles.checkBox}>
                                    {checked && <Check size={12} strokeWidth={3} />}
                                </span>
                                {label}
                            </button>
                        );
                    })}
                </div>
            </div>

            <div className={styles.divider}>
                <Label className={styles.fieldLabel}>Resource File Extension</Label>
                <div className={styles.segmented} role="group" aria-label="Resource file extension">
                    {resourceFormats.map(({ label, value }) => {
                        const active = (config.resourceFileExtension || ResourceFileExtension.YAML) === value;
                        return (
                            <button
                                key={value}
                                type="button"
                                aria-pressed={active}
                                className={`${styles.segment} ${active ? styles.segmentActive : ''}`}
                                onClick={() => handleChange('resourceFileExtension', value)}
                            >
                                {label}
                            </button>
                        );
                    })}
                </div>
            </div>
        </div>
    );
}

interface VersionChipProps {
    version: JetleafVersion;
    isSelected: boolean;
    onClick: () => void;
}

/** Compact Jetleaf + Dart version chip. */
function VersionChip({ version, isSelected, onClick }: VersionChipProps) {
    return (
        <button
            type="button"
            className={`${styles.versionChip} ${isSelected ? styles.versionChipSelected : ''}`}
            onClick={onClick}
            aria-pressed={isSelected}
        >
            <span className={styles.versionValue}>{version.version}</span>
            <span className={styles.sdkValue}>
                <svg className={styles.dartIcon} xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 640" fill="currentColor">
                    <path d="M442.6 142.9C439.8 142.8 437 142.7 434.1 142.7L170 142.7L313.2 70.7C320.6 66.3 332 64 343.6 64C357.1 64 373 73.2 380.6 80.8L442.6 142.8L442.6 142.9zM171.3 160.5L434.1 160.5C450.1 160.5 459.5 161.9 469.5 169.8L576 276.2L576 485L496.7 485.7L171.3 160.5zM160.5 437L160.5 174.8L484.3 498.6L485 576L272.8 576L174.7 477.8C163.4 466.5 160.5 462.5 160.5 437zM142.7 169.3L142.7 437C142.7 440.3 142.8 443.3 142.9 446.1L80.9 384.1C70.5 373.3 64 358.3 64 343.6C64 336.8 67.9 326.1 70.7 320L142.7 169.3z" />
                </svg>
                {version.dartSdk}
            </span>
        </button>
    );
}

/** Loading placeholder matching VersionChip. */
function VersionChipSkeleton() {
    return (
        <div className={`${styles.versionChip} ${styles.skeletonChip}`}>
            <span className={styles.skeletonBarWide} />
            <span className={styles.skeletonBar} />
        </div>
    );
}

/** Error state with retry. */
function JetleafVersionError({ onRefresh }: { onRefresh: () => void }) {
    return (
        <div className={styles.errorBox}>
            <div className={styles.errorHeading}>
                <AlertCircle size={16} />
                <span>Unable to load Jetleaf versions</span>
            </div>
            <p className={styles.errorText}>
                Please refresh to try again. If the issue persists, check your connection or contact support.
            </p>
            <button type="button" className={styles.retryButton} onClick={onRefresh}>
                Request again
            </button>
        </div>
    );
}
