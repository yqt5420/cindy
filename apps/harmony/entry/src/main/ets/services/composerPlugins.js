// Weak-network optimization (#16204): omit unused base64 plugin icons from
// `ghosts:composer-list` (830 KB -> ~5 KB), cache command metadata for 60s per
// (owner, host, workingDir), and automatically fall back to legacy arguments on
// older Desktop versions that reject the 2nd options argument.

const COMPOSER_PLUGIN_TTL_MS = 60 * 1000;
const MAX_CACHE_ENTRIES = 64;

const catalogCache = new Map();
const inFlightReads = new Map();
const legacyOptionsHosts = new Set();

function cacheKey(owner, host, dir) {
  return JSON.stringify([owner || '', host || '', dir || '']);
}

function isLegacyOptionsRejection(error) {
  if (!error) return false;
  const code = String(error.code || '').toUpperCase();
  if (code === 'INVALID_PARAMS' || code === 'BAD_REQUEST') return true;
  const msg = String(error.remoteMessage || error.message || '');
  return /invalid.?params|unexpected.*arg|too many.*arg/i.test(msg);
}

function pruneCache() {
  while (catalogCache.size > MAX_CACHE_ENTRIES) {
    catalogCache.delete(catalogCache.keys().next().value);
  }
}

export async function readComposerPlugins(call, { owner = '', host = '', dir = '', force = false } = {}) {
  const key = cacheKey(owner, host, dir);
  const now = Date.now();
  if (!force) {
    const cached = catalogCache.get(key);
    if (cached && cached.until > now) return cached.list;
    const flight = inFlightReads.get(key);
    if (flight) return flight;
  }

  const hostKey = owner + '\0' + host;
  const run = (async () => {
    const legacyArgs = dir ? [dir] : [];
    let raw;
    if (legacyOptionsHosts.has(hostKey)) {
      raw = await call('ghosts:composer-list', legacyArgs);
    } else {
      try {
        raw = await call('ghosts:composer-list', [dir || null, { iconRefs: 1, omitIcons: true }]);
      } catch (error) {
        if (!isLegacyOptionsRejection(error)) throw error;
        legacyOptionsHosts.add(hostKey);
        raw = await call('ghosts:composer-list', legacyArgs);
      }
    }
    const list = Array.isArray(raw) ? raw : [];
    catalogCache.delete(key);
    catalogCache.set(key, { list, until: Date.now() + COMPOSER_PLUGIN_TTL_MS });
    pruneCache();
    return list;
  })();

  inFlightReads.set(key, run);
  try {
    return await run;
  } finally {
    if (inFlightReads.get(key) === run) inFlightReads.delete(key);
  }
}

export function invalidateComposerPlugins({ owner = '', host = '' } = {}) {
  if (!owner && !host) {
    catalogCache.clear();
    inFlightReads.clear();
    legacyOptionsHosts.clear();
    return;
  }
  for (const key of [...catalogCache.keys()]) {
    const [kOwner, kHost] = JSON.parse(key);
    if ((!owner || kOwner === owner) && (!host || kHost === host)) catalogCache.delete(key);
  }
  for (const key of [...inFlightReads.keys()]) {
    const [kOwner, kHost] = JSON.parse(key);
    if ((!owner || kOwner === owner) && (!host || kHost === host)) inFlightReads.delete(key);
  }
  if (host) {
    for (const hostKey of [...legacyOptionsHosts]) {
      const sep = hostKey.indexOf('\0');
      const kOwner = sep >= 0 ? hostKey.slice(0, sep) : '';
      const kHost = sep >= 0 ? hostKey.slice(sep + 1) : hostKey;
      if ((!owner || kOwner === owner) && kHost === host) legacyOptionsHosts.delete(hostKey);
    }
  } else if (owner) {
    for (const hostKey of [...legacyOptionsHosts]) {
      if (hostKey.startsWith(owner + '\0')) legacyOptionsHosts.delete(hostKey);
    }
  }
}
