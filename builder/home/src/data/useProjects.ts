import { useEffect, useState } from 'react';
import {
  catalogOrder,
  projectCatalog,
  titleize,
  type StarterProject,
} from './projects';

const API = 'https://api.github.com/repos/jetleaf/starter/contents';
const RAW = 'https://raw.githubusercontent.com/jetleaf/starter/main';
const CACHE_KEY = 'jetleaf_starter_projects_v1';
const TTL = 1000 * 60 * 60;

type Cache = { timestamp: number; data: StarterProject[] };

function readCache(): StarterProject[] | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = window.localStorage.getItem(CACHE_KEY);
    if (!raw) return null;
    const cache = JSON.parse(raw) as Cache;
    if (!cache || !Array.isArray(cache.data)) return null;
    if (Date.now() - cache.timestamp > TTL) return null;
    return cache.data;
  } catch {
    return null;
  }
}

function writeCache(data: StarterProject[]) {
  try {
    window.localStorage.setItem(
      CACHE_KEY,
      JSON.stringify({ timestamp: Date.now(), data }),
    );
  } catch {
    // Storage can be full or disabled; the bundled catalogue still works.
  }
}

function describe(readme: string): string {
  const lines = readme.replace(/^---[\s\S]*?---/, '').split('\n');
  const paragraph: string[] = [];

  for (const line of lines) {
    const text = line.trim();
    if (!text) {
      if (paragraph.length) break;
      continue;
    }
    if (/^(#|!|\[|<|>|\||\* |-{3,}|`{3})/.test(text)) {
      if (paragraph.length) break;
      continue;
    }
    paragraph.push(text);
  }

  const plain = paragraph
    .join(' ')
    .replace(/`/g, '')
    .replace(/\*\*/g, '')
    .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1');

  return plain.length > 220 ? `${plain.slice(0, 217).trimEnd()}...` : plain;
}

async function readmeFor(name: string): Promise<string> {
  try {
    const response = await fetch(`${RAW}/${name}/README.md`);
    return response.ok ? response.text() : '';
  } catch {
    return '';
  }
}

async function fetchLive(): Promise<StarterProject[]> {
  const response = await fetch(API);
  if (!response.ok) throw new Error(String(response.status));

  const entries: unknown = await response.json();
  if (!Array.isArray(entries)) throw new Error('Unexpected response');

  const names = (entries as Array<{ type?: string; name?: string }>)
    .filter(
      (entry) =>
        entry.type === 'dir' && entry.name && !entry.name.startsWith('.'),
    )
    .map((entry) => entry.name as string);

  const known = new Map(projectCatalog.map((project) => [project.name, project]));

  const extras = await Promise.all(
    names
      .filter((name) => !known.has(name))
      .map(async (name): Promise<StarterProject> => {
        const desc = describe(await readmeFor(name));
        return {
          name,
          title: titleize(name),
          category: 'Sample project',
          desc:
            desc ||
            'A Jetleaf starter project. Open the repository to read its README.',
          packages: [],
        };
      }),
  );

  const all = [
    ...projectCatalog.filter((project) => names.includes(project.name)),
    ...extras,
  ];

  all.sort(
    (a, b) =>
      (catalogOrder.get(a.name) ?? 999) - (catalogOrder.get(b.name) ?? 999) ||
      a.name.localeCompare(b.name),
  );

  return all;
}

/**
 * The starter project index. Uses the bundled catalogue immediately, then the
 * GitHub directory list, cached in localStorage for an hour.
 */
export function useStarterProjects(): {
  projects: StarterProject[];
  live: boolean;
  loading: boolean;
} {
  const [projects, setProjects] = useState<StarterProject[]>(projectCatalog);
  const [live, setLive] = useState(false);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let cancelled = false;

    const cached = readCache();
    if (cached) {
      setProjects(cached);
      setLive(true);
      setLoading(false);
      return;
    }

    fetchLive()
      .then((data) => {
        if (cancelled) return;
        setProjects(data);
        setLive(true);
        writeCache(data);
      })
      .catch(() => {
        // Offline or rate limited: keep the bundled catalogue.
      })
      .finally(() => {
        if (!cancelled) setLoading(false);
      });

    return () => {
      cancelled = true;
    };
  }, []);

  return { projects, live, loading };
}
