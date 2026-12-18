import raw from './packages.json';

export type PackageVersion = {
  version: string;
  pubspec: {
    name: string;
    description?: string;
    version: string;
    homepage?: string;
    repository?: string;
    issue_tracker?: string;
    documentation?: string;
    environment?: { sdk?: string };
    dependencies?: Record<string, unknown>;
    [key: string]: unknown;
  };
  archive_url?: string;
  published: string;
};

export type PubPackage = {
  name: string;
  latest: PackageVersion;
  versions: PackageVersion[];
};

export type PackageGroup = {
  group: string;
  packages: PubPackage[];
};

export type JetleafPackage = PubPackage & { group: string };

const groups = raw as unknown as PackageGroup[];

export const packageGroups: PackageGroup[] = groups.map((group) => ({
  ...group,
  group: group.group.replace(/\s*packages$/i, ''),
}));

export function flattenGroups(groups: PackageGroup[]): JetleafPackage[] {
  return groups.flatMap((group) =>
    group.packages.map((pkg) => ({
      ...pkg,
      group: group.group.replace(/\s*packages$/i, ''),
    })),
  );
}

export const allPackages: JetleafPackage[] = flattenGroups(packageGroups);

export function getPackage(name: string): JetleafPackage | undefined {
  return allPackages.find((pkg) => pkg.name === name);
}

export function displayName(name: string): string {
  return name
    .replace(/_/g, ' ')
    .replace(/\b\w/g, (character) => character.toUpperCase());
}

export const docsByPackage: Record<string, string> = {
  jetleaf_web: '/docs/web/overview',
  jetleaf_security: '/docs/ecosystem/security',
  jetleaf_retry: '/docs/ecosystem/retry',
  jetleaf_data: '/docs/data/overview',
  jetleaf_validation: '/docs/ecosystem/validation',
  jetleaf_resource: '/docs/ecosystem/resource',
  jetleaf_scheduling: '/docs/ecosystem/scheduling',
  jetleaf_monitor: '/docs/ecosystem/actuator',
};

export function docsFor(name: string): string {
  return docsByPackage[name] ?? '/docs/intro';
}


export function descriptionOf(pkg: PubPackage): string {
  return (pkg.latest.pubspec.description ?? '').replace(/JetLeaf/g, 'Jetleaf');
}
