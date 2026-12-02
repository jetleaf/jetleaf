import Package from '../types/package';
import ProjectConfig, { JetleafVersion, ResourceFileExtension } from '../types/project_config';
import { PubDevPackage } from '../types/pubspec';

/**
 * Keys understood when reading / writing a shareable configuration URL.
 */
export const CONFIG_PARAM_KEYS = [
    'name',
    'description',
    'jetleaf',
    'sdk',
    'examples',
    'docker',
    'ci',
    'analysis',
    'gitignore',
    'format',
    'deps',
] as const;

/**
 * A single recorded generation, stored in localStorage.
 * Everything is JSON-serializable so a config can be restored or re-downloaded
 * without touching the network again.
 */
export interface HistoryEntry {
    id: string;
    timestamp: number;
    name: string;
    projectId: string;
    description: string;
    version: JetleafVersion;
    devtool?: PubDevPackage;
    includeExamples: boolean;
    generateDockerfile: boolean;
    addCICD: boolean;
    addAnalysisOptions: boolean;
    addGitIgnore: boolean;
    resourceFileExtension: ResourceFileExtension;
    packageIds: string[];
    packages: Package[];
}

const HISTORY_KEY = 'jetleaf_generator_history';
const HISTORY_LIMIT = 20;

/**
 * Copies text to the clipboard with a textarea fallback for browsers that
 * do not expose the async clipboard API.
 */
export async function copyText(text: string): Promise<boolean> {
    try {
        if (navigator.clipboard && window.isSecureContext) {
            await navigator.clipboard.writeText(text);
            return true;
        }
    } catch {
        // fall through to the legacy path
    }

    try {
        const area = document.createElement('textarea');
        area.value = text;
        area.style.position = 'fixed';
        area.style.opacity = '0';
        document.body.appendChild(area);
        area.select();
        const ok = document.execCommand('copy');
        document.body.removeChild(area);
        return ok;
    } catch {
        return false;
    }
}

/**
 * Builds a real `jl` command for the current configuration.
 *
 * `jl create` does not exist in Jetleaf 2.1 — the supported workflow is
 * `jl build` followed by `jl run`. CLI-only projects must opt out of web
 * auto-detection explicitly.
 */
export function buildCliCommand(config: ProjectConfig): string {
    const hasWeb = config.selectedPackages.some(pkg => pkg.id === 'jetleaf_web');
    const command = ['jl', 'build', '&&', 'jl', 'run', 'lib/main.dart'];

    if (!hasWeb) command.push('--', '--jetleaf.application.type=none');

    return command.join(' ');
}

/**
 * Serializes a configuration into URL query parameters.
 * Boolean flags are only emitted when enabled so links stay compact.
 */
export function buildConfigParams(config: ProjectConfig): URLSearchParams {
    const params = new URLSearchParams();

    if (config.projectName) params.set('name', config.projectName);
    if (config.description) params.set('description', config.description);
    if (config.version?.version) params.set('jetleaf', config.version.version);
    if (config.version?.dartSdk) params.set('sdk', config.version.dartSdk);

    if (config.includeExamples) params.set('examples', 'true');
    if (config.generateDockerfile) params.set('docker', 'true');
    if (config.addCICD) params.set('ci', 'true');
    if (config.addAnalysisOptions) params.set('analysis', 'true');
    if (config.addGitIgnore) params.set('gitignore', 'true');
    if (config.resourceFileExtension) params.set('format', config.resourceFileExtension);

    if (config.selectedPackages.length > 0) {
        params.set('deps', config.selectedPackages.map(pkg => pkg.id).join(','));
    }

    return params;
}

/**
 * Reads a boolean flag from the URL (`true`, `1`, `yes`, `on`).
 */
function readFlag(value: string | null): boolean | undefined {
    if (value === null) return undefined;
    return ['true', '1', 'yes', 'on'].includes(value.toLowerCase());
}

/**
 * Applies shareable URL parameters on top of a base configuration.
 * Package ids are resolved against the packages fetched by the marketplace.
 */
export function hydrateConfigFromParams(
    base: ProjectConfig,
    params: URLSearchParams,
    availablePackages: Package[],
): ProjectConfig {
    const updates: Partial<ProjectConfig> = {};

    const name = params.get('name');
    if (name !== null) {
        updates.projectName = name;
        updates.projectId = generateId(name);
    }

    const description = params.get('description');
    if (description !== null) updates.description = description;

    const jetleaf = params.get('jetleaf');
    const sdk = params.get('sdk');
    if (jetleaf && base.version) {
        updates.version = {
            ...base.version,
            version: jetleaf,
            dartSdk: sdk || base.version.dartSdk,
        };
    } else if (sdk && base.version) {
        updates.version = { ...base.version, dartSdk: sdk };
    }

    const examples = readFlag(params.get('examples'));
    if (examples !== undefined) updates.includeExamples = examples;

    const docker = readFlag(params.get('docker'));
    if (docker !== undefined) updates.generateDockerfile = docker;

    const ci = readFlag(params.get('ci'));
    if (ci !== undefined) updates.addCICD = ci;

    const analysis = readFlag(params.get('analysis'));
    if (analysis !== undefined) updates.addAnalysisOptions = analysis;

    const gitignore = readFlag(params.get('gitignore'));
    if (gitignore !== undefined) updates.addGitIgnore = gitignore;

    const format = params.get('format');
    if (format && Object.values(ResourceFileExtension).includes(format as ResourceFileExtension)) {
        updates.resourceFileExtension = format as ResourceFileExtension;
    }

    const deps = params.get('deps');
    if (deps !== null) {
        const ids = deps.split(',').map(id => id.trim()).filter(Boolean);
        const byId = new Map(availablePackages.map(pkg => [pkg.id, pkg]));
        updates.selectedPackages = ids.map(id => byId.get(id)).filter((pkg): pkg is Package => Boolean(pkg));
    }

    return base.cloneWith(updates);
}

/**
 * Local (non-regex) copy of the project-id normalization used by Utils.
 * Kept here to avoid a circular import between utilities.
 */
function generateId(name: string): string {
    return name
        .toLowerCase()
        .replace(/[^a-z0-9]+/g, '_')
        .replace(/^[^a-z]+/, '')
        .replace(/_+$/g, '');
}

/**
 * Rebuilds a ProjectConfig from a stored history entry.
 */
export function configFromHistory(entry: HistoryEntry, availablePackages: Package[]): ProjectConfig {
    const byId = new Map(availablePackages.map(pkg => [pkg.id, pkg]));
    const packages = entry.packages?.length
        ? entry.packages.map(pkg => Package.fromCache(pkg))
        : entry.packageIds.map(id => byId.get(id)).filter((pkg): pkg is Package => Boolean(pkg));

    return ProjectConfig.default().cloneWith({
        projectName: entry.name,
        projectId: entry.projectId,
        description: entry.description,
        version: entry.version,
        devtool: entry.devtool,
        includeExamples: entry.includeExamples,
        generateDockerfile: entry.generateDockerfile,
        addCICD: entry.addCICD,
        addAnalysisOptions: entry.addAnalysisOptions,
        addGitIgnore: entry.addGitIgnore,
        resourceFileExtension: entry.resourceFileExtension,
        selectedPackages: packages,
    });
}

/**
 * Creates a history snapshot from the current configuration.
 */
export function historyEntryFromConfig(config: ProjectConfig): HistoryEntry {
    return {
        id: `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`,
        timestamp: Date.now(),
        name: config.projectName,
        projectId: config.projectId,
        description: config.description,
        version: JSON.parse(JSON.stringify(config.version)) as JetleafVersion,
        devtool: config.devtool ? JSON.parse(JSON.stringify(config.devtool)) as PubDevPackage : undefined,
        includeExamples: config.includeExamples,
        generateDockerfile: config.generateDockerfile,
        addCICD: config.addCICD,
        addAnalysisOptions: config.addAnalysisOptions,
        addGitIgnore: config.addGitIgnore,
        resourceFileExtension: config.resourceFileExtension,
        packageIds: config.selectedPackages.map(pkg => pkg.id),
        packages: JSON.parse(JSON.stringify(config.selectedPackages)) as Package[],
    };
}

/** Reads generation history from localStorage. */
export function readHistory(): HistoryEntry[] {
    try {
        const raw = localStorage.getItem(HISTORY_KEY);
        if (!raw) return [];
        const parsed = JSON.parse(raw);
        return Array.isArray(parsed) ? parsed as HistoryEntry[] : [];
    } catch {
        return [];
    }
}

/** Persists a generation entry, keeping only the most recent ones. */
export function addHistoryEntry(config: ProjectConfig): HistoryEntry[] {
    const entry = historyEntryFromConfig(config);
    const history = [entry, ...readHistory()].slice(0, HISTORY_LIMIT);
    try {
        localStorage.setItem(HISTORY_KEY, JSON.stringify(history));
    } catch {
        // storage unavailable / quota exceeded — history is best-effort
    }
    return history;
}

/** Removes a single entry by id. */
export function removeHistoryEntry(id: string): HistoryEntry[] {
    const history = readHistory().filter(entry => entry.id !== id);
    try {
        localStorage.setItem(HISTORY_KEY, JSON.stringify(history));
    } catch {
        // ignore
    }
    return history;
}

/** Clears all recorded generations. */
export function clearHistory(): HistoryEntry[] {
    try {
        localStorage.removeItem(HISTORY_KEY);
    } catch {
        // ignore
    }
    return [];
}
