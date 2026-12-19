import { useEffect, useState } from 'react';
import { packageGroups, type PackageGroup } from './packages';

const API = 'https://api.jetleaf.hapnium.com/api/packages';
const CACHE_KEY = 'jetleaf_packages_cache_v1';
const TTL = 1000 * 60 * 60;

type Cache = { timestamp: number; data: PackageGroup[] };

function readCache(): PackageGroup[] | null {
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

/**
 * Returns the bundled package catalogue, then refreshes it from the API when
 * the browser has no fresh cache entry.
 */
export function usePackageGroups(): PackageGroup[] {
  const [groups, setGroups] = useState<PackageGroup[]>(packageGroups);

  useEffect(() => {
    const cached = readCache();
    if (cached) {
      setGroups(cached);
      return;
    }

    let cancelled = false;
    fetch(API)
      .then((response) =>
        response.ok
          ? response.json()
          : Promise.reject(new Error(String(response.status))),
      )
      .then((data: PackageGroup[]) => {
        if (cancelled || !Array.isArray(data)) return;
        setGroups(data);
        try {
          window.localStorage.setItem(
            CACHE_KEY,
            JSON.stringify({ timestamp: Date.now(), data }),
          );
        } catch {
          // Storage can be full or disabled; the bundled snapshot still works.
        }
      })
      .catch(() => {
        // Offline or blocked: keep the bundled snapshot.
      });

    return () => {
      cancelled = true;
    };
  }, []);

  return groups;
}
